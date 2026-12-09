#!/usr/bin/env ruby
# frozen_string_literal: true

# Fails unless the built chef-powershell gem actually contains the compiled DLLs.
# A gem built without them installs fine but cannot run PowerShell.

require "rubygems/package"

gem_path = ARGV[0] || Dir.glob("chef-powershell-*.gem").max_by { |f| File.mtime(f) }
abort "No chef-powershell gem found to verify" unless gem_path

arch = ENV["PROCESSOR_ARCHITECTURE"].to_s.empty? ? "AMD64" : ENV["PROCESSOR_ARCHITECTURE"]
required = %w{
  Chef.PowerShell.Wrapper.dll
  ijwhost.dll
  vcruntime140.dll
  vcruntime140_1.dll
  msvcp140.dll
}.map { |dll| "bin/ruby_bin_folder/#{arch}/#{dll}" }

files = Gem::Package.new(gem_path).spec.files
# Windows file names are case-insensitive and the build emits "Chef.Powershell.Wrapper.dll"
# while the gem loads "Chef.PowerShell.Wrapper.dll", so compare without regard to case.
present = files.map(&:downcase)
missing = required.reject { |dll| present.include?(dll.downcase) }
abort "#{File.basename(gem_path)} is missing DLLs: #{missing.join(", ")}" unless missing.empty?

puts "#{File.basename(gem_path)} contains all #{required.size} required DLLs (#{files.size} files total)"
