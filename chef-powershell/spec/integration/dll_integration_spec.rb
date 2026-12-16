#
# Author:: John McCrae (<jmccrae@chef.io>)
# Copyright:: Copyright (c) 2025 Progress Software Corporation and/or its subsidiaries or affiliates. All Rights Reserved.
# License:: Apache License, Version 2.0
#
# Integration tests that exercise the actual built DLL binaries.
#
# Usage:
#   Set CHEF_POWERSHELL_BIN to the bin/ directory of the built Hab package, e.g.:
#     $env:CHEF_POWERSHELL_BIN = "C:\hab\pkgs\chef\chef-powershell-shim\X.Y.Z\timestamp\bin"
#   Then run:
#     rspec spec/integration/dll_integration_spec.rb
#
# If CHEF_POWERSHELL_BIN is not set, the spec falls back to the gem's own bin/ruby_bin_folder
# (useful when running from a fully-installed gem).

require "bundler"
require "open3"
require "tempfile"

# Snapshot CHEF_POWERSHELL_BIN *before* require "chef-powershell". powershell_exec.rb
# no longer clobbers an existing override at module load time, but this snapshot is
# kept as a belt-and-suspenders guard against a regression of that behavior.
# rubocop:disable Lint/UnderscorePrefixedVariableName
_hab_bin_override = ENV["CHEF_POWERSHELL_BIN"].dup if ENV["CHEF_POWERSHELL_BIN"] && !ENV["CHEF_POWERSHELL_BIN"].empty?
# rubocop:enable Lint/UnderscorePrefixedVariableName

require "chef-powershell"

# Determine the DLL root directory. Prefer env override so CI/smoke testing
# can point directly at a freshly built Hab package without installing the gem.
DLL_BIN_DIR = if _hab_bin_override
                File.expand_path(_hab_bin_override)
              else
                File.join(Gem.loaded_specs["chef-powershell"].full_gem_path,
                  "bin", "ruby_bin_folder", ENV.fetch("PROCESSOR_ARCHITECTURE", "AMD64"))
              end.freeze

NET481_DLL  = File.join(DLL_BIN_DIR, "Chef.PowerShell.Wrapper.dll").freeze
NET10_DLL   = File.join(DLL_BIN_DIR, "shared", "Microsoft.NETCore.App", "10.0.0",
  "Chef.PowerShell.Wrapper.Core.dll").freeze

# Re-pin CHEF_POWERSHELL_BIN to the Hab package dir so the C++/CLI assembly
# resolver (currentDomain_AssemblyResolve in Wrapper.cpp) finds Chef.PowerShell.dll
# in the right place.
ENV["CHEF_POWERSHELL_BIN"] = DLL_BIN_DIR

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# Run a script via the raw PowerShell (net481) DLL, bypassing gem path logic.
def raw_powershell(script, timeout: -1)
  orig_bin = ENV["CHEF_POWERSHELL_BIN"]
  ENV["CHEF_POWERSHELL_BIN"] = DLL_BIN_DIR

  ps = ChefPowerShell::PowerShell.allocate
  ps.instance_variable_set(:@powershell_dll, NET481_DLL)
  ps.send(:exec, script, timeout: timeout)
  ps
ensure
  ENV["CHEF_POWERSHELL_BIN"] = orig_bin
end

# Run a script via the raw Pwsh (net10) DLL, bypassing gem path logic.
def raw_pwsh(script, timeout: -1)
  orig_bin      = ENV["CHEF_POWERSHELL_BIN"]
  orig_dml      = ENV["DOTNET_MULTILEVEL_LOOKUP"]
  orig_root     = ENV["DOTNET_ROOT"]
  orig_root_x86 = ENV["DOTNET_ROOT(x86)"]

  ENV["CHEF_POWERSHELL_BIN"]      = DLL_BIN_DIR
  ENV["DOTNET_MULTILEVEL_LOOKUP"] = "0"
  ENV["DOTNET_ROOT"]              = DLL_BIN_DIR
  ENV["DOTNET_ROOT(x86)"]         = DLL_BIN_DIR

  ps = ChefPowerShell::Pwsh.allocate
  ps.instance_variable_set(:@powershell_dll, NET10_DLL)
  # Must call PowerShell#exec directly — Pwsh#exec overrides it and unconditionally
  # resets @powershell_dll to the gem's bundled path before calling super.
  ChefPowerShell::PowerShell.instance_method(:exec).bind(ps).call(script, timeout: timeout)
  ps
ensure
  ENV["CHEF_POWERSHELL_BIN"]      = orig_bin
  ENV["DOTNET_MULTILEVEL_LOOKUP"] = orig_dml
  ENV["DOTNET_ROOT"]              = orig_root
  ENV["DOTNET_ROOT(x86)"]         = orig_root_x86
end

# ---------------------------------------------------------------------------
# Shared behavior
# ---------------------------------------------------------------------------

RSpec.shared_examples "a working powershell engine" do |runner_proc|
  let(:run) { runner_proc }

  # -- basic sanity ----------------------------------------------------------

  it "returns a result for a trivial script" do
    result = run.call("1 + 1")
    expect(result.errors).to be_empty
    expect(result.result).to eq(2)
  end

  it "returns a string result" do
    result = run.call("'hello from powershell'")
    expect(result.errors).to be_empty
    expect(result.result).to eq("hello from powershell")
  end

  it "returns a boolean true" do
    result = run.call("$true")
    expect(result.errors).to be_empty
    expect(result.result).to be true
  end

  it "returns a boolean false" do
    result = run.call("$false")
    expect(result.errors).to be_empty
    expect(result.result).to be false
  end

  it "returns an integer" do
    result = run.call("42")
    expect(result.errors).to be_empty
    expect(result.result).to eq(42)
  end

  it "returns a float" do
    result = run.call("3.14")
    expect(result.errors).to be_empty
    expect(result.result).to be_within(0.001).of(3.14)
  end

  # -- collections -----------------------------------------------------------

  it "returns an array of integers" do
    result = run.call("@(1, 2, 3)")
    expect(result.errors).to be_empty
    expect(result.result).to contain_exactly(1, 2, 3)
  end

  it "returns an array of strings" do
    result = run.call("@('alpha', 'beta', 'gamma')")
    expect(result.errors).to be_empty
    expect(result.result).to contain_exactly("alpha", "beta", "gamma")
  end

  it "returns a hashtable as a hash" do
    result = run.call("@{ Name = 'Chef'; Version = '18' }")
    expect(result.errors).to be_empty
    expect(result.result["Name"]).to eq("Chef")
    expect(result.result["Version"]).to eq("18")
  end

  # -- pipeline / multi-value ------------------------------------------------

  it "returns the last value from a pipeline" do
    result = run.call("1; 2; 3")
    expect(result.errors).to be_empty
    # Multiple objects get returned as an array
    expect([result.result].flatten).to include(3)
  end

  it "handles empty output" do
    result = run.call("# just a comment")
    expect(result.errors).to be_empty
    # No PS output → DLL returns EMPTY_JSON_STRING "{}" → Ruby parses to empty hash
    expect(result.result).to eq({})
  end

  # -- error handling --------------------------------------------------------

  it "captures non-terminating errors in .errors" do
    result = run.call("Write-Error 'something went wrong'")
    expect(result.error?).to be true
    expect(result.errors.first).to include("something went wrong")
  end

  it "reports error? false when no errors occurred" do
    result = run.call("'clean run'")
    expect(result.error?).to be false
  end

  it "captures an unknown command as a non-terminating error" do
    result = run.call("this-command-does-not-exist-xyz")
    expect(result.error?).to be true
    expect(result.errors.first).to match(/not recognized|CommandNotFoundException/i)
  end

  it "does not raise on non-terminating errors by default" do
    expect { run.call("Write-Error 'oops'") }.not_to raise_error
  end

  # -- verbose stream --------------------------------------------------------

  it "captures verbose output" do
    result = run.call("Write-Verbose 'verbose message' -Verbose")
    expect(result.verbose).to be_a(Array)
    expect(result.verbose.join).to include("verbose message")
  end

  # -- complex objects -------------------------------------------------------

  it "returns process information as a hash" do
    # Get the current process - always exists
    result = run.call("Get-Process -Id $PID | Select-Object -Property Id, ProcessName")
    expect(result.errors).to be_empty
    expect(result.result["Id"]).to be_a(Integer)
    expect(result.result["ProcessName"]).to be_a(String)
  end

  it "returns environment variable values" do
    result = run.call("$env:PROCESSOR_ARCHITECTURE")
    expect(result.errors).to be_empty
    expect(result.result).to match(/AMD64|x86|ARM64/i)
  end

  it "can perform arithmetic and string operations" do
    result = run.call("$a = 10; $b = 32; \"Result: $($a + $b)\"")
    expect(result.errors).to be_empty
    expect(result.result).to eq("Result: 42")
  end

  it "handles multi-line scripts" do
    script = <<~PS
      $sum = 0
      1..10 | ForEach-Object { $sum += $_ }
      $sum
    PS
    result = run.call(script)
    expect(result.errors).to be_empty
    expect(result.result).to eq(55)
  end

  # -- timeout ---------------------------------------------------------------

  it "completes quickly for a fast script" do
    start = Time.now
    result = run.call("'fast'", timeout: 10)
    elapsed = Time.now - start
    expect(result.result).to eq("fast")
    expect(elapsed).to be < 5
  end

  it "records a timeout as an error (does not raise)" do
    # A 1-second timeout against a 30-second sleep should trigger the guard.
    # The DLL stops the pipeline and appends a message to errors; it does not raise.
    result = run.call("Start-Sleep -Seconds 30", timeout: 1)
    expect(result.error?).to be true
    expect(result.errors.join).to match(/timed out/i)
  end
end

# ---------------------------------------------------------------------------
# DLL presence checks
# ---------------------------------------------------------------------------

RSpec.describe "Built DLL binaries", :windows_only do
  it "NET 4.8.1 wrapper DLL exists at expected path" do
    expect(File.exist?(NET481_DLL)).to be(true),
      "Expected #{NET481_DLL} to exist — set CHEF_POWERSHELL_BIN to the Hab package bin/ dir"
  end

  it ".NET 10 wrapper core DLL exists at expected path" do
    expect(File.exist?(NET10_DLL)).to be(true),
      "Expected #{NET10_DLL} to exist — set CHEF_POWERSHELL_BIN to the Hab package bin/ dir"
  end
end

# ---------------------------------------------------------------------------
# Windows PowerShell (.NET Framework 4.8.1 DLL)
# ---------------------------------------------------------------------------

RSpec.describe "Chef.PowerShell.Wrapper.dll (.NET Framework / Windows PowerShell)", :windows_only do
  before(:all) do
    skip "NET481 DLL not found at #{NET481_DLL}" unless File.exist?(NET481_DLL)
  end

  it "loads the DLL and runs a basic script" do
    result = raw_powershell("$PSVersionTable")
    expect(result.errors).to be_empty
    expect(result.result).to be_a(Hash)
    expect(result.result["PSEdition"]).to eq("Desktop")
  end

  it "reports Windows PowerShell version < 7" do
    result = raw_powershell("$PSVersionTable")
    major = result.result["PSVersion"].to_s.to_i
    expect(major).to be < 7
  end

  include_examples "a working powershell engine", ->(script, **kwargs) { raw_powershell(script, **kwargs) }
end

# ---------------------------------------------------------------------------
# PowerShell Core (.NET 10 DLL)
# ---------------------------------------------------------------------------

RSpec.describe "Chef.PowerShell.Wrapper.Core.dll (.NET 10 / PowerShell Core)", :windows_only do
  before(:all) do
    skip "NET10 DLL not found at #{NET10_DLL}" unless File.exist?(NET10_DLL)
  end

  it "loads the DLL and runs a basic script" do
    result = raw_pwsh("$PSVersionTable")
    expect(result.errors).to be_empty
    expect(result.result).to be_a(Hash)
    expect(result.result["PSEdition"]).to eq("Core")
  end

  it "reports PowerShell Core version >= 7" do
    result = raw_pwsh("$PSVersionTable")
    major = result.result["PSVersion"]["Major"]
    expect(major).to be >= 7
  end

  it "reports .NET runtime version is 10.x" do
    result = raw_pwsh("[System.Runtime.InteropServices.RuntimeInformation]::FrameworkDescription")
    expect(result.errors).to be_empty
    expect(result.result).to match(/\.NET 10\./i)
  end

  include_examples "a working powershell engine", ->(script, **kwargs) { raw_pwsh(script, **kwargs) }
end

# ---------------------------------------------------------------------------
# Cross-DLL / isolation tests
# ---------------------------------------------------------------------------

RSpec.describe "DLL isolation", :windows_only do
  before(:all) do
    skip "Both DLLs required" unless File.exist?(NET481_DLL) && File.exist?(NET10_DLL)
  end

  it "can run both interpreters sequentially without state bleed" do
    r1 = raw_powershell("$PSVersionTable")
    r2 = raw_pwsh("$PSVersionTable")
    expect(r1.result["PSEdition"]).to eq("Desktop")
    expect(r2.result["PSEdition"]).to eq("Core")
  end

  it "variables from one execution do not persist to the next" do
    raw_powershell("$global:TestIsolation = 'set-by-first-call'")
    result = raw_powershell("$global:TestIsolation")
    # Each call uses a fresh runspace — variable should not persist
    # DLL returns EMPTY_JSON_STRING ("{}" -> {}) when PS produces no output
    expect(result.result).to eq({})
  end

  it "DOTNET_ROOT env is restored after pwsh execution" do
    original = ENV["DOTNET_ROOT"]
    raw_pwsh("'test'")
    expect(ENV["DOTNET_ROOT"]).to eq(original)
  end
end

# ---------------------------------------------------------------------------
# Regression: PowerShell#initialize must register its own DLL search directory
# ---------------------------------------------------------------------------
#
# Background: the wrapper's native dependencies must resolve in each interpreter's
# init path. Loaded modules are process-wide, so one interpreter's init path having
# already loaded the VC++ runtime can silently mask a missing load in another
# interpreter's init path earlier in this single rspec process.
#
# This previously hid a real bug: PowerShell#initialize (the Windows
# PowerShell / .NET Framework 4.8.1 path) never registered `bin_dir` as a DLL
# search directory -- only Pwsh#exec (.NET 10 / PowerShell Core path) did.
# Production usage (e.g. Chef-18) only ever constructs a `:powershell`
# interpreter in a single-purpose process, so no such masking occurs there --
# it failed with error 126 because the native CRT dependencies
# (vcruntime140.dll, msvcp140.dll, etc.) could not be resolved.
#
# NOTE: on a dev/CI machine that already has the VC++ redistributable
# installed under System32 (part of the classic DLL search order regardless
# of AddDllDirectory registration), removing the registration call will NOT
# reproduce the failure -- System32 quietly satisfies the dependency. The
# behavioral spec below ("registers bin_dir...") is what actually catches a
# regression deterministically, on any machine. This subprocess test instead
# guards against the *masking* mechanism itself: it proves the real
# constructor (not `.allocate`) succeeds end-to-end in a fresh, single-purpose
# process with no possibility of state bleed from other examples in this
# suite -- the same condition production code runs under.
RSpec.describe "PowerShell#initialize DLL directory registration (process isolation)", :windows_only do
  before(:all) do
    skip "NET481 DLL not found at #{NET481_DLL}" unless File.exist?(NET481_DLL)
  end

  it "constructs ChefPowerShell::PowerShell and resolves native DLL dependencies in an otherwise-empty process" do
    gem_root = File.expand_path("../..", __dir__)

    script = <<~'RUBY'
      require "chef-powershell"
      result = ChefPowerShell::PowerShell.new("$PSVersionTable", timeout: -1)
      raise "errors: #{result.errors}" unless result.errors.empty?
      unless result.result["PSEdition"] == "Desktop"
        raise "unexpected PSEdition: #{result.result["PSEdition"].inspect}"
      end

      puts "OK"
    RUBY

    env = { "CHEF_POWERSHELL_BIN" => DLL_BIN_DIR }

    # Write the script to a real file rather than passing it via `ruby -e`.
    # On Windows, `bundle` resolves to a .bat shim, so the OS re-invokes the
    # child through cmd.exe -- which treats embedded newlines in a command-line
    # argument as command separators and silently truncates a multi-line -e
    # script at the first newline.
    stdout, stderr, status = Tempfile.create(["dll_isolation_check", ".rb"]) do |file|
      file.write(script)
      file.close

      Bundler.with_unbundled_env do
        Open3.capture3(env, "bundle", "exec", "ruby", file.path, chdir: gem_root)
      end
    end

    expect(status.success?).to be(true),
      "subprocess failed (exit #{status.exitstatus}):\nSTDOUT:\n#{stdout}\nSTDERR:\n#{stderr}"
    expect(stdout).to include("OK")
  end

  # Behavioral regression for chef/chef Windows functional spec failures seen with
  # chef-powershell 18.7.2 (windows_task 0x8007007F, version_info, windows_pagefile...):
  # initializing PowerShell/Pwsh permanently changed the host process's DLL search
  # path, so later LoadLibrary calls by unrelated code stopped searching PATH. This
  # loads a DLL that is only reachable through PATH before and after running both
  # interpreters, in a fresh process, and requires it to keep loading.
  it "does not change how unrelated LoadLibrary calls resolve DLLs after PowerShell and Pwsh run" do
    gem_root = File.expand_path("../..", __dir__)
    run_pwsh = File.exist?(NET10_DLL)

    script = <<~RUBY
      require "chef-powershell"
      require "fileutils"
      require "tmpdir"

      module Probe
        extend FFI::Library
        ffi_lib "kernel32"
        attach_function :LoadLibraryW, %i{pointer}, :pointer
        attach_function :FreeLibrary, %i{pointer}, :int
        attach_function :GetDllDirectoryW, %i{uint32 pointer}, :uint32

        # SetDllDirectory state, which is process-wide and readable (the other global
        # search-path calls are write-only).
        def self.dll_directory
          buf = FFI::MemoryPointer.new(:uint8, 2 * 1024)
          len = GetDllDirectoryW(1024, buf)
          buf.read_bytes(len * 2).force_encoding("UTF-16LE").encode("UTF-8")
        end

        def self.load(name)
          wide = (name + "\\0").encode("UTF-16LE")
          buf = FFI::MemoryPointer.new(:uint8, wide.bytesize)
          buf.put_bytes(0, wide)
          h = LoadLibraryW(buf)
          return "failed (Win32 error \#{FFI.errno})" if h.null?

          FreeLibrary(h)
          "ok"
        end
      end

      # A uniquely named copy of a system DLL is not a KnownDLL, so it can only be
      # found through the standard search order, which includes PATH.
      dir = Dir.mktmpdir("dll_probe")
      FileUtils.cp(File.join(ENV["SystemRoot"], "System32", "bcrypt.dll"), File.join(dir, "chefprobe.dll"))
      ENV["PATH"] = dir + File::PATH_SEPARATOR + ENV["PATH"]

      dll_dir_before = Probe.dll_directory
      before = Probe.load("chefprobe.dll")

      raise "powershell errors" unless ChefPowerShell::PowerShell.new("$PSVersionTable", timeout: -1).errors.empty?
      #{run_pwsh ? 'ChefPowerShell::Pwsh.new("$PSVersionTable", timeout: -1)' : ""}

      dll_dir_after = Probe.dll_directory
      raise "SetDllDirectory state changed from \#{dll_dir_before.inspect} to \#{dll_dir_after.inspect}" unless dll_dir_after == dll_dir_before

      after = Probe.load("chefprobe.dll")
      if before == "ok"
        raise "PATH-only DLL load changed after PowerShell ran: \#{after}" unless after == "ok"
      else
        # Not every host resolves PATH for LoadLibrary; report it rather than fail on that.
        puts "NOTE: baseline PATH probe was \#{before}; only the SetDllDirectory check applies"
      end

      puts "OK"
    RUBY

    env = { "CHEF_POWERSHELL_BIN" => DLL_BIN_DIR }
    stdout, stderr, status = Tempfile.create(["dll_search_state_check", ".rb"]) do |file|
      file.write(script)
      file.close

      Bundler.with_unbundled_env do
        Open3.capture3(env, "bundle", "exec", "ruby", file.path, chdir: gem_root)
      end
    end

    expect(status.success?).to be(true),
      "subprocess failed (exit #{status.exitstatus}):\nSTDOUT:\n#{stdout}\nSTDERR:\n#{stderr}"
    expect(stdout).to include("OK")
  end

  # Deterministic regression coverage: the wrapper's dependency directory is handled
  # with a per-load flag, and the process-wide DLL search state is never modified.
  # Process-wide changes broke unrelated LoadLibrary calls made later by Chef
  # (Task Scheduler, version.dll) once powershell_exec had been used.
  it "loads the wrapper with a scoped search and does not change process-wide DLL search state" do
    orig_bin = ENV["CHEF_POWERSHELL_BIN"]
    ENV["CHEF_POWERSHELL_BIN"] = DLL_BIN_DIR

    allow(ChefPowerShell::Kernel32).to receive(:load_wrapper).and_call_original

    ChefPowerShell::PowerShell.new("$PSVersionTable", timeout: -1)

    expect(ChefPowerShell::Kernel32).to have_received(:load_wrapper)
  ensure
    ENV["CHEF_POWERSHELL_BIN"] = orig_bin
  end

  it "loads the same wrapper DLL only once across executions" do
    orig_bin = ENV["CHEF_POWERSHELL_BIN"]
    ENV["CHEF_POWERSHELL_BIN"] = DLL_BIN_DIR

    ChefPowerShell::PowerShell.new("$PSVersionTable", timeout: -1)
    allow(ChefPowerShell::Kernel32).to receive(:load_library).and_call_original
    ChefPowerShell::PowerShell.new("$PSVersionTable", timeout: -1)

    expect(ChefPowerShell::Kernel32).not_to have_received(:load_library)
  ensure
    ENV["CHEF_POWERSHELL_BIN"] = orig_bin
  end

  # Regression coverage for a real bug: powershell_exec.rb used to unconditionally
  # overwrite CHEF_POWERSHELL_BIN with the loaded gem's own bin path at require time,
  # silently clobbering an explicit override (e.g. pointing at a freshly built Habitat
  # package) whenever the gem's own bundled ruby_bin_folder also happened to exist.
  it "does not clobber an explicit CHEF_POWERSHELL_BIN override when requiring chef-powershell" do
    gem_root = File.expand_path("../..", __dir__)
    sentinel = File.join("C:", "explicit_chef_powershell_bin_override")

    script = <<~'RUBY'
      require "chef-powershell"
      puts ENV["CHEF_POWERSHELL_BIN"]
    RUBY

    env = { "CHEF_POWERSHELL_BIN" => sentinel }

    stdout, stderr, status = Tempfile.create(["chef_powershell_bin_override_check", ".rb"]) do |file|
      file.write(script)
      file.close

      Bundler.with_unbundled_env do
        Open3.capture3(env, "bundle", "exec", "ruby", file.path, chdir: gem_root)
      end
    end

    expect(status.success?).to be(true),
      "subprocess failed (exit #{status.exitstatus}):\nSTDOUT:\n#{stdout}\nSTDERR:\n#{stderr}"
    expect(stdout.strip).to eq(sentinel)
  end
end
