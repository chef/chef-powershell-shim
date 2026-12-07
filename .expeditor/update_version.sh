#!/bin/sh

############################################################################
# What is this script?
#
# Chef uses a workflow tool called Expeditor to manage version bumps, changelogs
# and releases. After a PR is merged Expeditor calls this script to update the
# gem version and its lockfile entry to match the root VERSION file.
############################################################################

set -evx

VERSION=$(cat VERSION)

sed -i -r "s/^(\s*)VERSION = \".+\"/\1VERSION = \"${VERSION}\"/" chef-powershell/lib/chef-powershell/version.rb

# Update the version inside Gemfile.lock. The gem is a path gem, so only its own version line changes;
# this is a text edit (as in chef/chef) rather than `bundle update`, which needs network access and the
# right working directory, and can pull in unrelated gem updates.
sed -i -r "s/^(\s+chef-powershell \()[^)]+(\))/\1${VERSION}\2/" chef-powershell/Gemfile.lock

# Once Expeditor finishes executing this script, it will commit the changes and push
# the commit as a new tag corresponding to the value in the VERSION file.
