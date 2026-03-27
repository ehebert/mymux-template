# mymux build system

.PHONY: all build test build-mcp clean

all: build-mcp build

build-mcp:
	cd mymux-mcp-server && npm install && npm run build
	mkdir -p Resources
	cp mymux-mcp-server/dist/mymux-mcp-server.mjs Resources/

build:
	swift build -c release

test:
	swift test

clean:
	swift package clean
	rm -rf mymux-mcp-server/dist mymux-mcp-server/node_modules Resources
