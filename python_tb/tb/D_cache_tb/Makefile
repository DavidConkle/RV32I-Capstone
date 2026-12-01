# The simulator we want to run our tests with.
SIM ?= icarus

# The top-level language of the design (verilog or vhdl).
TOPLEVEL_LANG ?= verilog

# Source paths relative to the D_cache_tb folder
VERILOG_SOURCES = l1_data_cache_tb.sv ../../../src/CurrentlyUnused/L1_data_cache.sv

# Top level verilog module name
COCOTB_TOPLEVEL = l1_data_cache_tb

# Python test filename without .py
COCOTB_TEST_MODULES = test_l1_data_cache

# Enable waveform generation.
WAVES = 1

# Includes cocotb's Makefiles which define the build and simulation flows for each supported simulator.
# This must be included *after* all of the variables above are defined.
include $(shell cocotb-config --makefiles)/Makefile.sim