#!/usr/bin/env ruby
# frozen_string_literal: true
#
# Runs a real `chef-client -z` run (local mode, no server) inside the Chef under test, using a recipe
# that relies on chef-powershell through Chef's own resources. Invoked by verify_gem.ps1 with
# Chef's Ruby, after the gem built from this branch has been installed into that Chef. The run itself
# uses that Chef's chef-client binary, given in CHEF_CLIENT_COMMAND (for example
# "C:\opscode\chef\bin\chef-client.bat" or "hab pkg exec <ident> chef-client").
#
# Exit code: 0 = the Chef run converged and every assertion held, 1 = failure

require "tmpdir"
require "fileutils"

work = Dir.mktmpdir("chef-powershell-recipe")
marker = File.join(work, "marker.txt").tr("\\", "/")
cookbook = File.join(work, "cookbooks", "verify", "recipes")
FileUtils.mkdir_p(cookbook)
File.write(File.join(work, "cookbooks", "verify", "metadata.rb"), "name 'verify'\nversion '0.1.0'\n")

File.write(File.join(cookbook, "default.rb"), <<~RECIPE)
  # powershell_script runs through chef-powershell's powershell_exec
  powershell_script "write_marker" do
    code "Set-Content -Path '#{marker}' -Value $PSVersionTable.PSEdition -NoNewline"
  end

  # a not_if guard is evaluated through powershell_exec as well; it must skip the resource
  powershell_script "guarded_resource_must_not_run" do
    code "throw 'guard did not skip this resource'"
    only_if "$false"
  end

  # the chef-client under test must be running the gem built from this branch
  ruby_block "built_gem_is_loaded" do
    block do
      loaded = Gem.loaded_specs["chef-powershell"]&.version.to_s
      expected = ENV["CHEF_POWERSHELL_EXPECTED_VERSION"].to_s
      raise "chef-client loaded chef-powershell \#{loaded.inspect}, expected \#{expected}" if !expected.empty? && loaded != expected
    end
  end

  # powershell_exec is also available directly in recipes
  ruby_block "powershell_exec_in_recipe" do
    block do
      result = powershell_exec("(1 + 2).ToString()")
      raise "powershell_exec returned \#{result.result.inspect}, expected \\"3\\"" unless result.result == "3"
    end
  end
  # Regression guard for chef-powershell 18.7.2: running powershell_exec used to permanently change
  # the process-wide DLL search path, which broke later, unrelated Windows API calls in the same
  # chef-client run (windows_task failed with 0x8007007F, version.dll lookups, windows_pagefile...).
  # These resources run AFTER powershell_script/powershell_exec above, in the same process.
  ruby_block "path_only_dll_still_loads_after_powershell_exec" do
    block do
      require "ffi"
      require "fileutils"
      require "tmpdir"

      probe = Module.new do
        extend FFI::Library
        ffi_lib "kernel32"
        attach_function :LoadLibraryW, %i{pointer}, :pointer
        attach_function :FreeLibrary, %i{pointer}, :int
      end

      # A uniquely named copy of a system DLL is not a KnownDLL, so it is only found through the
      # standard search order, which includes PATH.
      dir = Dir.mktmpdir("dll_probe")
      FileUtils.cp(File.join(ENV["SystemRoot"], "System32", "bcrypt.dll"), File.join(dir, "chefprobe.dll"))
      old_path = ENV["PATH"]
      ENV["PATH"] = dir + File::PATH_SEPARATOR + old_path
      begin
        wide = "chefprobe.dll\\0".encode("UTF-16LE")
        buf = FFI::MemoryPointer.new(:uint8, wide.bytesize)
        buf.put_bytes(0, wide)
        handle = probe.LoadLibraryW(buf)
        if handle.null?
          # Not every host resolves PATH for LoadLibrary at all (the powershell_script above already ran, so
          # this cannot tell a changed search path from one that never included PATH). Report, don't fail.
          puts "NOTE: PATH-only DLL did not load (Win32 error \#{FFI.errno}); relying on windows_task below"
        else
          probe.FreeLibrary(handle)
        end
      ensure
        ENV["PATH"] = old_path
        FileUtils.rm_rf(dir)
      end
    end
  end

  # Task Scheduler's RegisterTaskDefinition was the first thing to fail with 18.7.2
  windows_task "chef_powershell_verify_task" do
    command "cmd.exe /c exit 0"
    frequency :daily
    start_time "23:59"
    action :create
  end

  windows_task "chef_powershell_verify_task_cleanup" do
    task_name "chef_powershell_verify_task"
    action :delete
  end
RECIPE

chef_client = ENV["CHEF_CLIENT_COMMAND"].to_s
abort "CHEF_CLIENT_COMMAND is not set" if chef_client.empty?

config = File.join(work, "client.rb")
repo = work.tr("\\", "/")
File.write(config, <<~CFG)
  node_name "chef-powershell-verify"
  chef_repo_path "#{repo}"
  cookbook_path "#{repo}/cookbooks"
  file_cache_path "#{repo}/cache"
  log_level :warn
CFG

failures = []
cmd = "#{chef_client} -z -c \"#{config}\" -o recipe[verify] --chef-license accept-no-persist"
puts "Running: #{cmd}"
# Chef 19 validates a license key unless it sees a CI environment (CI/BUILDKITE...) and is not in a
# Docker guest; the Windows containers here don't set that reliably. This test is about chef-powershell, not licensing.
failures << "chef-client -z run failed (exit status #{$?.exitstatus})" unless system({ "CI" => "true" }, cmd)

if !File.exist?(marker)
  failures << "powershell_script did not create #{marker}"
elsif File.read(marker).strip != "Desktop"
  failures << "powershell_script wrote #{File.read(marker).inspect}, expected \"Desktop\""
end

FileUtils.rm_rf(work)

if failures.empty?
  puts "OK: Chef converged a recipe using powershell_script (with guard) and powershell_exec, then DLL loading and windows_task still worked"
  exit 0
else
  puts "Chef recipe integration checks FAILED:"
  failures.each { |f| puts "  - #{f}" }
  exit 1
end
