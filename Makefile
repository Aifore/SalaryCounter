# 在仓库根目录使用。build / run / install / update 都面向 macOS。
ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
INSTALL_DIR := $(or $(SALARYCOUNTER_INSTALL_DIR),/Applications)

.PHONY: build run install update test

build:
	bash "$(ROOT)/build.sh"

run: build
	bash "$(ROOT)/scripts/restart-app.sh" "$(ROOT)/build/SalaryCounter.app"

install: build
	bash "$(ROOT)/scripts/install-app.sh" "$(ROOT)/build/SalaryCounter.app"
	bash "$(ROOT)/scripts/restart-app.sh" "$(INSTALL_DIR)/SalaryCounter.app"

update:
	bash "$(ROOT)/scripts/update.sh"

test:
	bash "$(ROOT)/scripts/test.sh"
