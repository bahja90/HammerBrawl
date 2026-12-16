#!/bin/sh
set -e

# Xcode Cloud post-clone hook (Apple gives 25 FREE compute hours/month — 0 GitHub Actions minutes!)
# Runs the full HammerBrawlCore unit test suite before Xcode Cloud archives & ships to TestFlight.
echo "Running HammerBrawlCore Swift unit tests in Xcode Cloud..."
cd "$CI_PRIMARY_REPOSITORY_PATH"
swift test --disable-sandbox
