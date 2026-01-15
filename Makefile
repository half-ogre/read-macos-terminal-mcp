BINARY_NAME := read-macos-terminal-mcp

.PHONY: help build test lint install uninstall clean

.DEFAULT_GOAL := help

help:
	@echo "Available targets:"
	@echo "  build      Build the binary"
	@echo "  test       Run tests"
	@echo "  lint       Run go vet, staticcheck, and check formatting"
	@echo "  install    Build and register in Claude settings"
	@echo "  uninstall  Remove from Claude settings"
	@echo "  clean      Remove the binary"

build:
	go mod tidy
	go fmt ./...
	go build -o $(BINARY_NAME)

test:
	go test ./... -v

lint:
	go vet ./...
	staticcheck ./...
	@unformatted=$$(gofmt -l .); \
	if [ -n "$$unformatted" ]; then \
		echo "Files need formatting:"; \
		echo "$$unformatted"; \
		exit 1; \
	else \
		echo "All files formatted correctly"; \
	fi

install: build
	./$(BINARY_NAME) --install-claude

uninstall:
	./$(BINARY_NAME) --uninstall-claude

clean:
	rm -f $(BINARY_NAME)
