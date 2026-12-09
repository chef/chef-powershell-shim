<!-- usage documentation: http://expeditor-docs.es.chef.io/configuration/changelog/ -->
This changelog lists individual merged pull requests to chef-powershell and is geared towards developers.

<!-- latest_release 18.7.2 -->
## [v18.7.2](https://github.com/chef/chef-powershell-shim/tree/v18.7.2) (2026-12-09)

#### Merged Pull Requests
- CHEF-45984: Compare gem DLL names case-insensitively in the release check [#449](https://github.com/chef/chef-powershell-shim/pull/449) ([neha-p6](https://github.com/neha-p6))
<!-- latest_release -->

<!-- release_rollup since=18.6.6 -->
### Changes not yet released to stable

#### Merged Pull Requests
- CHEF-45984: Compare gem DLL names case-insensitively in the release check [#449](https://github.com/chef/chef-powershell-shim/pull/449) ([neha-p6](https://github.com/neha-p6)) <!-- 18.7.2 -->
- CHEF-45984: Release gem via Artifactory on merge, rubygems.org on promote [#440](https://github.com/chef/chef-powershell-shim/pull/440) ([neha-p6](https://github.com/neha-p6)) <!-- 18.7.1 -->
- CI: build the chef-powershell gem and install it into unreleased Chef 18/19 for real; move lint/spellcheck out of verify [#437](https://github.com/chef/chef-powershell-shim/pull/437) ([neha-p6](https://github.com/neha-p6)) <!-- 18.7.0 -->
- CHEF-45984: Update Gemfile.lock in Expeditor version bump without bundle update [#439](https://github.com/chef/chef-powershell-shim/pull/439) ([neha-p6](https://github.com/neha-p6)) <!-- 18.6.9 -->
- Fixing a buildkite issue [#435](https://github.com/chef/chef-powershell-shim/pull/435) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Converting to an SDK Style project [#432](https://github.com/chef/chef-powershell-shim/pull/432) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- OOpsy, hab isn&#39;t installed in buildkite [#431](https://github.com/chef/chef-powershell-shim/pull/431) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- updating release branch configuration [#430](https://github.com/chef/chef-powershell-shim/pull/430) ([muthuja](https://github.com/muthuja)) <!-- 18.6.8 -->
- [CVE-2026-84008] - Correcting a CVE [#418](https://github.com/chef/chef-powershell-shim/pull/418) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Updating FFI-Yajl support [#416](https://github.com/chef/chef-powershell-shim/pull/416) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Update README with branch structure change notice [#415](https://github.com/chef/chef-powershell-shim/pull/415) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Add CONTRIBUTING.md and sync SECURITY.md from chef/knife [#413](https://github.com/chef/chef-powershell-shim/pull/413) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Backport SECURITY, CODE_OF_CONDUCT, COPYRIGHT, and sonar-project.properties from main [#410](https://github.com/chef/chef-powershell-shim/pull/410) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Add Copilot instructions with DCO sign-off and initials-based branch prefix rules [#381](https://github.com/chef/chef-powershell-shim/pull/381) ([tpowell-progress](https://github.com/tpowell-progress)) <!-- 18.6.8 -->
- Adding the bits to push to Artifactory [#386](https://github.com/chef/chef-powershell-shim/pull/386) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Fixing the build [#385](https://github.com/chef/chef-powershell-shim/pull/385) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- No-op: trigger Expeditor version bump on 18-Stable [#384](https://github.com/chef/chef-powershell-shim/pull/384) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Updating the shell script to correctly update both version files [#383](https://github.com/chef/chef-powershell-shim/pull/383) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Add local_build_gems.ps1: run build_gems.ps1 in a Windows Server 2022 Core container [#379](https://github.com/chef/chef-powershell-shim/pull/379) ([tpowell-progress](https://github.com/tpowell-progress)) <!-- 18.6.8 -->
- Harden CHEF_POWERSHELL_BIN/architecture resolution and fix a native assembly-resolve crash [#382](https://github.com/chef/chef-powershell-shim/pull/382) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Sync 18-Stable solution with main: upgrade to .NET 10 [#377](https://github.com/chef/chef-powershell-shim/pull/377) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
- Fix error 126 by registering DLL search directory for Windows PowerShell [#366](https://github.com/chef/chef-powershell-shim/pull/366) ([johnmccrae](https://github.com/johnmccrae)) <!-- 18.6.8 -->
<!-- release_rollup -->

<!-- latest_stable_release -->
## [v18.6.6](https://github.com/chef/chef-powershell-shim/tree/v18.6.6) (2025-10-31)

#### Merged Pull Requests
- Don&#39;t use hardcoded AMD64 architecture for paths [#350](https://github.com/chef/chef-powershell-shim/pull/350) ([johnmccrae](https://github.com/johnmccrae))
- Holy Cow is PowerShell busted [#349](https://github.com/chef/chef-powershell-shim/pull/349) ([johnmccrae](https://github.com/johnmccrae))
<!-- latest_stable_release -->