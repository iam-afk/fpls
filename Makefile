FPC      ?= fpc
DATA     ?= testdata
BUILD    := build
UNITS    := $(BUILD)/units
FPCFLAGS ?= -O2 -gl
FPCFLAGS += -B -Mobjfpc -Sh -Sa -Ci -Cr -Co -vewn -Fusrc -FU$(UNITS) -FE$(BUILD)

SRC      := $(wildcard src/*.pas src/*.lpr src/*.inc)
TESTSRC  := $(wildcard tests/*.pas tests/*.lpr)
PYTESTS  := $(wildcard python/test_tp7*.py) python/test_tpu_dump.py
CLIS     := $(BUILD)/fplex $(BUILD)/fpparse $(BUILD)/fpfmt $(BUILD)/tpudump $(BUILD)/fpsema $(BUILD)/tp7types $(BUILD)/tp7stub

.PHONY: all test leaks pytest prototest compare clean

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
	FPLS_DATA=$(DATA) $(BUILD)/fptests

$(BUILD)/fpleaks: $(SRC) $(TESTSRC) | $(UNITS)
	$(FPC) $(FPCFLAGS) -O- -gh -Futests -o$@ tests/fptests.lpr

leaks: $(BUILD)/fpleaks
	FPLS_DATA=$(DATA) $(BUILD)/fpleaks 2>$(BUILD)/heaptrc.txt; rc=$$?; cat $(BUILD)/heaptrc.txt; \
	test $$rc = 0 && grep -q '^0 unfreed memory blocks' $(BUILD)/heaptrc.txt

pytest:
	@rc=0; for t in $(PYTESTS); do echo "== $$t"; python3 $$t $(DATA) || rc=1; done; exit $$rc

prototest: $(BUILD)/fpls
	python3 tools/pyproto.py $(DATA)

compare: all
	python3 tools/compare.py lex $(FILES)
	python3 tools/compare.py parse $(FILES)
	python3 tools/compare.py fmt $(FILES)

clean:
	rm -rf $(BUILD)
