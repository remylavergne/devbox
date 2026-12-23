.PHONY: install build
build:
	./bin/devbox build
install: build
	mkdir -p "$(HOME)/.local/bin"
	ln -sfn "$(CURDIR)/bin/devbox" "$(HOME)/.local/bin/devbox"
