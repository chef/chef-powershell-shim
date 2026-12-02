#!/usr/bin/env ruby
# frozen_string_literal: true
#
# Integration test run against a real Chef installation (Omnibus or Habitat) to prove
# that THIS repo's chef-powershell code (not whatever version Chef vendored/bundled at
# its own build time) is what actually executes powershell_exec.
#
# This is intentionally invoked through Chef's own Ruby (embedded/Habitat), after verify_gem.ps1
# has installed the gem built from this branch into that Chef, so it reproduces what a real Chef run does.
#
# Usage: ruby chef_gem_integration_test.rb
# Exit code: 0 = all checks passed, 1 = one or more failures

require "chef-powershell"
include ChefPowerShell::ChefPowerShellModule::PowerShellExec

failures = []

spec = Gem.loaded_specs["chef-powershell"]
puts "Loaded chef-powershell #{spec&.version} from #{spec&.full_gem_path || "$LOAD_PATH override"}"

# When the harness tells us where this repo's lib/ lives, prove the code actually executing is that
# code and not the copy Chef bundled. Comparing file content is stricter than comparing versions,
# which are often identical between the bundled gem and a PR.
if (expected_lib = ENV["CHEF_POWERSHELL_EXPECTED_LIB"]) && !expected_lib.empty?
  require "digest"
  loaded_file = ChefPowerShell::ChefPowerShellModule::PowerShellExec.instance_method(:powershell_exec).source_location&.first
  expected_file = File.join(expected_lib, "chef-powershell", "powershell_exec.rb")
  if loaded_file.nil? || !File.exist?(expected_file)
    failures << "could not locate the loaded (#{loaded_file.inspect}) or expected (#{expected_file}) powershell_exec.rb"
  elsif Digest::SHA256.file(loaded_file).hexdigest != Digest::SHA256.file(expected_file).hexdigest
    failures << "powershell_exec.rb loaded from #{loaded_file} does not match this repo's #{expected_file}; the PR's gem is not what is being tested"
  else
    puts "Verified the loaded powershell_exec.rb (#{loaded_file}) matches this repo's code"
  end
end

# Prove Chef activated the gem built from this branch, not the version it shipped with.
if (expected_version = ENV["CHEF_POWERSHELL_EXPECTED_VERSION"]) && !expected_version.empty?
  if spec.nil? || spec.version.to_s != expected_version
    failures << "Chef activated chef-powershell #{spec&.version.inspect}, expected the built #{expected_version}"
  end
end
if (expected_dir = ENV["CHEF_POWERSHELL_EXPECTED_GEM_DIR"]) && !expected_dir.empty?
  actual_dir = spec&.full_gem_path
  if actual_dir.nil? || File.expand_path(actual_dir).downcase != File.expand_path(expected_dir).downcase
    failures << "chef-powershell was loaded from #{actual_dir.inspect}, expected #{expected_dir}"
  end
end

begin
  result = powershell_exec("$PSVersionTable", :powershell)
  if result.result["PSEdition"] != "Desktop"
    failures << ":powershell PSEdition was #{result.result["PSEdition"].inspect}, expected \"Desktop\""
  end
  puts ":powershell PSEdition: #{result.result["PSEdition"]}"
rescue => e
  failures << ":powershell raised #{e.class}: #{e.message}"
end

begin
  result = powershell_exec("$PSVersionTable", :pwsh)
  if result.result["PSEdition"] != "Core"
    failures << ":pwsh PSEdition was #{result.result["PSEdition"].inspect}, expected \"Core\""
  end
  major = result.result["PSVersion"]["Major"]
  failures << ":pwsh PSVersion.Major was #{major.inspect}, expected >= 7" unless major.to_i >= 7
  puts ":pwsh PSEdition: #{result.result["PSEdition"]}, PSVersion.Major: #{major}"
rescue => e
  failures << ":pwsh raised #{e.class}: #{e.message}"
end

begin
  result = powershell_exec("this-command-does-not-exist")
  failures << "non-terminating error was not captured in .error?" unless result.error?
  puts "OK: running a nonexistent command (deliberate) set .error? to #{result.error?}"
rescue => e
  failures << "non-terminating error case raised #{e.class}: #{e.message}"
end

begin
  powershell_exec!("throw 'boom'")
  failures << "powershell_exec! did not raise for a terminating error"
rescue ChefPowerShell::PowerShellExceptions::PowerShellCommandFailed
  puts "OK: powershell_exec! on a deliberate `throw 'boom'` raised PowerShellCommandFailed (terminating errors must surface; the check fails if it does NOT raise)"
rescue => e
  failures << "powershell_exec! raised the wrong error class #{e.class}: #{e.message}"
end

if failures.empty?
  puts "All chef-powershell integration checks passed"
  exit 0
else
  puts "Chef-powershell integration checks FAILED:"
  failures.each { |f| puts "  - #{f}" }
  exit 1
end
