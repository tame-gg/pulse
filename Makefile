.PHONY: generate icons test build open clean

generate: icons
	xcodegen generate

icons:
	python3 Scripts/generate_icons.py

test: generate
	./Scripts/test.sh

build: generate
	./Scripts/build_release.sh

open: generate
	open Pulse.xcodeproj

clean:
	rm -rf build
