.PHONY: validate test check-host config-amd64 config-arm64 build-amd64 build-arm64

validate:
	python3 scripts/validate.py

test:
	python3 -m unittest discover -s tests -v

check-host:
	./scripts/check-host.sh

config-amd64:
	./scripts/prepare-live-build.sh amd64

config-arm64:
	./scripts/prepare-live-build.sh arm64

build-amd64:
	./scripts/build-image.sh amd64

build-arm64:
	./scripts/build-image.sh arm64
