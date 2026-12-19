# =============================================================================
# File   : scripts/setup.tcl
# Purpose: Library and LEF setup for gpdk045 / gsclib045
#          lib/ and lef/ live inside the project tree
# Corners: slow_vdd1v0  (setup / worst-case)
#          fast_vdd1v0  (hold  / best-case)
# =============================================================================

set DESIGN_NAME "fir4"
set TOP_MODULE  "fir4"

# ─── Paths relative to scripts/ directory ────────────────────────────────────
set SCRIPT_DIR  [file dirname [file normalize [info script]]]
set PROJECT_DIR [file dirname $SCRIPT_DIR]

set LIB_DIR  ${PROJECT_DIR}/lib
set LEF_DIR  ${PROJECT_DIR}/lef
set OUT_DIR  ${PROJECT_DIR}/output

# ─── Liberty files ────────────────────────────────────────────────────────────
# Synthesis uses slow corner (worst-case setup -- conservative and safe).
#
# Libraries:
#   basicCells    -- combinational + single-bit flops (DFF, latches, gates, buffers)
#   multibitsDFF  -- banked 2/4-bit flip-flops. Genus picks these up automatically
#                   during syn_map if multiple flops share clk+rst+en; they pack
#                   tighter and route shorter (~10-20% area saving on wide regs).
#
# Optional extra supplies (not loaded here -- enable if you instantiate IO pads or
# run a multi-VDD flow):
#   slow_vdd1v2_basicCells.lib              -- 1.2V over-drive core (slow corner)
#   slow_vdd1v0_extvdd1v0.lib               -- 1.0V IO cells, 1.0V core
#   slow_vdd1v0_extvdd1v2.lib               -- 1.0V core, 1.2V IO
#   slow_vdd1v2_extvdd1v0.lib               -- 1.2V core, 1.0V IO
#   slow_vdd1v2_extvdd1v2.lib               -- 1.2V core + 1.2V IO
#   slow_vdd1v0_extvdd1v0_extvddb1v2.lib    -- triple supply (1.0V core, 1.0V IO, 1.2V backup)
set_db library [list \
    ${LIB_DIR}/slow_vdd1v0_basicCells.lib    \
    ${LIB_DIR}/slow_vdd1v0_multibitsDFF.lib  \
]

# ─── LEF files (tech LEF must be listed first) ───────────────────────────────
# Do NOT load gsclib045_multibitsDFF.lef: gsclib045_macro.lef already contains
# the SDFF2RX1/SDFF2RX2/SDFF4RX1/SDFF4RX2 abstracts. Loading both triggers
# PHYS-107 "Duplicate macro definition" for every banked-DFF cell. The .lib
# still needs loading (see library list above) -- only the LEF is redundant.
set_db lef_library [list \
    ${LEF_DIR}/gsclib045_tech.lef  \
    ${LEF_DIR}/gsclib045_macro.lef \
]

# ─── Dont-use cells (guarded — only applied if matching cells exist) ──────────
# Tries to exclude weakest drive-strength cells; skips silently if none found.
# Update the pattern below once you know the exact weak-cell naming in your lib.
foreach pattern {*/*X0 */*_X0 */*_0 */*D0BWP*} {
    set _du [get_lib_cells -quiet ${pattern}]
    if {[llength ${_du}] > 0} {
        set_dont_use ${_du}
        puts "\[setup.tcl\] set_dont_use applied for pattern: ${pattern}"
        break
    }
}
unset -nocomplain _du

# ─── LEF-less utility cells ──────────────────────────────────────────────────
# basicCells.lib declares FILL*, ISO*, HSW*/FSW*, LS* (level shifters) and
# BHD* without matching LEF abstracts -- they are physical-only cells inserted
# later (addFiller) or multi-VDD helpers we don't use. set_dont_use prevents
# syn_map from ever selecting them and silences the PHYS-279 warnings.
foreach pattern {FILL* ISO*LX1* ISO*HX1* HSW*X1 FSW*X1 LS*X* BHD*} {
    set _du [get_lib_cells -quiet ${pattern}]
    if {[llength ${_du}] > 0} {
        set_dont_use ${_du}
    }
}
unset -nocomplain _du

# ─── Global timing / fanout limits ────────────────────────────────────────────
puts "\n\[setup.tcl\] Library setup done"
puts "  LIB (slow basic)  : ${LIB_DIR}/slow_vdd1v0_basicCells.lib"
puts "  LIB (slow mb-DFF) : ${LIB_DIR}/slow_vdd1v0_multibitsDFF.lib"
puts "  LEF tech          : ${LEF_DIR}/gsclib045_tech.lef"
puts "  LEF macro         : ${LEF_DIR}/gsclib045_macro.lef  (includes SDFF2R*/SDFF4R*)"
puts "  OUT               : ${OUT_DIR}\n"
