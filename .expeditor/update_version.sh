#!/bin/sh

############################################################################
# What is this script?
#
# Chef uses a workflow tool called Expeditor to manage version bumps, changelogs
# and releases. After a PR is merged Expeditor calls this script to update the
# gem version and its lockfile to match the root VERSION file.
############################################################################

set -evx

VERSION=$(cat VERSION)

sed -i -r "s/^(\s*)VERSION = \".+\"/\1VERSION = \"${VERSION}\"/" chef-powershell/lib/chef-powershell/version.rb

# Update the version inside Gemfile.lock
(cd chef-powershell && bundle update chef-powershell --jobs=7 --conservative)

# Once Expeditor finishes executing this script, it will commit the changes and push
# the commit as a new tag corresponding to the value in the VERSION file.
