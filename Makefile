.PHONY: build run clean verify

build:
	./Scripts/build_app.sh

run: build
	open -na "build/Force Quit.app"

verify:
	@xattr -cr "build/Force Quit.app" 2>/dev/null || true
	codesign --verify --deep --strict --verbose=2 "build/Force Quit.app"

clean:
	rm -rf build dist
