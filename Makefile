.PHONY: project test build build-release open clean

project: ## Generate Airy.xcodeproj from project.yml
	@command -v xcodegen >/dev/null 2>&1 || { echo "XcodeGen is not installed. Run: brew install xcodegen"; exit 1; }
	xcodegen generate

test: ## Run the engine tests
	swift test --package-path Packages/CleanerKit

build: project ## Build the app without signing
	xcodebuild -project Airy.xcodeproj -scheme Airy -configuration Debug -destination 'platform=macOS' \
		-derivedDataPath build CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO build

build-release: project ## Build the Universal release configuration without signing, and check both architectures
	xcodebuild -project Airy.xcodeproj -scheme Airy -configuration Release -destination 'generic/platform=macOS' \
		-derivedDataPath build ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
		CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO build
	scripts/check-universal.sh build/Build/Products/Release/Airy.app

open: project
	open Airy.xcodeproj

clean:
	rm -rf build Airy.xcodeproj
