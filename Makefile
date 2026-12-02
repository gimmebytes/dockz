.DEFAULT_GOAL := help

.PHONY: help build test smoke-test smoke-test-existing smoke-test-failure

help:
	@echo "DockZ development targets:"
	@echo "  make build                 Build and sign build/DockZ.app"
	@echo "  make test                  Run the in-process unit tests"
	@echo "  make smoke-test            Rebuild, then run the VM/Docker smoke test"
	@echo "  make smoke-test-existing   Run the smoke test with the existing app build"
	@echo "  make smoke-test-failure    Rebuild and verify failure cleanup via port-forward"

build:
	./scripts/build-and-bundle-app.sh

test:
	swift run -c release DockzApp test

smoke-test: build
	./scripts/vm-smoke-test.sh

smoke-test-existing:
	./scripts/vm-smoke-test.sh

smoke-test-failure: build
	DOCKZ_SMOKE_FAIL_AT=port-forward ./scripts/vm-smoke-test.sh