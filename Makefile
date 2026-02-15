APP_NAME := ReadTerminalMCP
APP_DIR := app
APP_BUNDLE := Read macOS Terminal MCP.app
.PHONY: help build test clean

.DEFAULT_GOAL := help

help:
	@echo "Available targets:"
	@echo "  build        Build the app bundle"
	@echo "  test         Run tests"
	@echo "  clean        Remove built artifacts"

build:
	cd $(APP_DIR) && swift build -c release
	mkdir -p "$(APP_BUNDLE)/Contents/MacOS"
	cp $(APP_DIR)/.build/release/$(APP_NAME) "$(APP_BUNDLE)/Contents/MacOS/"
	cp $(APP_DIR)/Info.plist "$(APP_BUNDLE)/Contents/"
	codesign --force --sign "Apple Development" "$(APP_BUNDLE)"

test:
	cd $(APP_DIR) && swift test

clean:
	rm -rf "$(APP_BUNDLE)"
	rm -rf $(APP_DIR)/.build
