XCODEGEN ?= xcodegen
SCHEME ?= ReaderFlow
DESTINATION ?= generic/platform=iOS Simulator
IPHONE_DESTINATION ?= platform=iOS Simulator,name=iPhone 17 Pro
IPAD_DESTINATION ?= platform=iOS Simulator,name=iPad Pro 13-inch (M5)
TEST_DESTINATION ?= $(IPHONE_DESTINATION)

.PHONY: generate build build-iphone build-ipad test clean

generate:
	$(XCODEGEN) generate

build:
	xcodebuild -scheme $(SCHEME) -destination '$(DESTINATION)' build

build-iphone:
	xcodebuild -scheme $(SCHEME) -destination '$(IPHONE_DESTINATION)' build

build-ipad:
	xcodebuild -scheme $(SCHEME) -destination '$(IPAD_DESTINATION)' build

test:
	xcodebuild -scheme $(SCHEME) -destination '$(TEST_DESTINATION)' test

clean:
	rm -rf build DerivedData
