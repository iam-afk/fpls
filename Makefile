FPC      ?= fpc
DATA     ?= testdata
TP7      ?= ../TP
BUILD    := build
UNITS    := $(BUILD)/units
FPCFLAGS ?= -O3 -gl
FPCFLAGS += -B -Mobjfpc -Sh -Sa -Ci -Cr -Co -vewn -Fusrc -FU$(UNITS) -FE$(BUILD)

SRC      := $(wildcard src/*.pas src/*.lpr src/*.inc)
TESTSRC  := $(wildcard tests/*.pas tests/*.lpr)
CLIS     := $(BUILD)/fplex $(BUILD)/fpparse $(BUILD)/fpfmt $(BUILD)/tpudump $(BUILD)/fpsema $(BUILD)/tp7types $(BUILD)/tp7stub

.PHONY: all bench test leaks lsptest clean

all: $(BUILD)/fpls $(CLIS)

$(UNITS):
	mkdir -p $@

$(BUILD)/fpls: $(SRC) | $(UNITS)
	$(FPC) $(FPCFLAGS) src/fpls.lpr

$(CLIS): $(BUILD)/%: src/%cli.lpr $(SRC) | $(UNITS)
	$(FPC) $(FPCFLAGS) -o$@ $<

$(BUILD)/fptests: $(SRC) $(TESTSRC) | $(UNITS)
	$(FPC) $(FPCFLAGS) -Futests tests/fptests.lpr

test: $(BUILD)/fptests
	FPLS_DATA=$(DATA) FPLS_TP7=$(TP7) $(BUILD)/fptests

$(BUILD)/fpleaks: $(SRC) $(TESTSRC) | $(UNITS)
	$(FPC) $(FPCFLAGS) -O- -gh -Futests -o$@ tests/fptests.lpr

leaks: $(BUILD)/fpleaks
	FPLS_DATA=$(DATA) FPLS_TP7=$(TP7) $(BUILD)/fpleaks 2>$(BUILD)/heaptrc.txt; rc=$$?; cat $(BUILD)/heaptrc.txt; \
	test $$rc = 0 && grep -q '^0 unfreed memory blocks' $(BUILD)/heaptrc.txt

lsptest: $(BUILD)/fpls
	FPLS_TP7=$(TP7) python3 tests/lsp/run.py $(DATA)

$(BUILD)/fpbench: tools/fpbench.lpr $(SRC) | $(UNITS)
	$(FPC) $(FPCFLAGS) tools/fpbench.lpr

bench: $(BUILD)/fpbench
	$(BUILD)/fpbench src/fplsp.pas

clean:
	rm -rf $(BUILD)
