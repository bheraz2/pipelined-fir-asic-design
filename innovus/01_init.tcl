# =============================================================================
# File   : innovus/scripts/01_init.tcl
# Purpose: Import synthesized netlist + technology into Innovus
#          Sources paths, reads LEF/liberty, loads netlist + SDC,
#          and commits the design for floorplanning
#
# Run    : innovus -batch -files innovus/scripts/01_init.tcl \
#                  -log innovus/output/01_init.log
# =============================================================================

# ─── Paths (relative to project root) ────────────────────────────────────────
set PROJECT_DIR  [file normalize [file join [file dirname [info script]] ../..]]
set SYN_OUT      ${PROJECT_DIR}/output
set LIB_DIR      ${PROJECT_DIR}/lib
set LEF_DIR      ${PROJECT_DIR}/lef
set INV_OUT      ${PROJECT_DIR}/innovus/output

set DESIGN_NAME  "fir4"

# ─── 1. Set LEF paths (init_design loads LEF + timing libs together) ─────────
# Do NOT use read_physical -lef here: it puts the design in physical-only mode
# so init_design ignores MMMC timing libs (TCLCMD-1239) and re-loads the same
# LEFs, causing duplicate via definitions (IMPLF-223).
puts "\n=== Setting LEF paths ==="
# multibitsDFF.lef intentionally omitted -- macro.lef already defines the
# SDFF2R*/SDFF4R* abstracts; loading both triggers PHYS-107 duplicate-macro
# warnings. The multibitsDFF.lib is still loaded via MMMC (see mmmc.tcl).
set init_lef_file [list \
    ${LEF_DIR}/gsclib045_tech.lef  \
    ${LEF_DIR}/gsclib045_macro.lef \
]

# ─── 2. Point init_design at the MMMC file ───────────────────────────────────
# Sourcing mmmc.tcl inline creates the MMMC objects but init_design then reads
# ZERO .lib files ("Created 0 new cells from 0 timing libraries" in the log).
# init_mmmc_file makes init_design execute the MMMC commands itself and load
# every library_set referenced by an analysis view.
puts "\n=== Setting MMMC file ==="
set init_mmmc_file ${PROJECT_DIR}/innovus/scripts/mmmc.tcl

# ─── 3. Set netlist path — do NOT use read_netlist ───────────────────────────
# read_netlist auto-inits the design in physical-only mode (no timing libs loaded).
# Using set init_verilog lets init_design load netlist + timing libs together.
puts "\n=== Setting Netlist Path ==="
set init_verilog   ${SYN_OUT}/${DESIGN_NAME}_netlist.v
set init_top_cell  ${DESIGN_NAME}

# Scan DEF is read AFTER init_design (see below) — init_scan_def is not a
# real variable in Innovus 25.x.

# ─── 3b. Set process node explicitly (prevents 90nm auto-detect + IMPEXT-3530)
setDesignMode -process 45

# ─── 4. Initialize design (loads timing libs from MMMC + netlist together) ───
# Analysis views are activated inside mmmc.tcl (during init_design's MMMC
# phase) — that is the only scope in which set_analysis_view can run before
# the design is fully initialized, and it is required so init_design actually
# loads the .lib files belonging to the active views.
puts "\n=== Initializing Design ==="
init_design

# ─── 4b. Load scan-chain DEF (written by Genus connect_scan_chains) ─────────
# Must happen AFTER init_design. defIn reads the SCANCHAINS section so
# IMPSP-9099 does not fire during place_design.
set SCAN_DEF ${SYN_OUT}/${DESIGN_NAME}_scan.def
if {[file exists $SCAN_DEF]} {
    puts "\n=== Reading Scan DEF ==="
    puts "  Scan DEF : $SCAN_DEF"
    defIn $SCAN_DEF
} else {
    puts "\n=== WARNING: Scan DEF not found — placement may fail ==="
    puts "  Missing : $SCAN_DEF  (rerun Genus first)"
}

# ─── 5. Sanity-check timing library ──────────────────────────────────────────
puts "\n=== Checking Timing Library ==="
checkTimingLibrary

puts "  Setup view : view_setup  (libs_slow / rc_worst / 125C)"
puts "  Hold  view : view_hold   (libs_fast / rc_best  / -40C)"

# ─── 6. Save initialized database ────────────────────────────────────────────
saveDesign ${INV_OUT}/${DESIGN_NAME}_init.enc

puts "\n=== 01_init.tcl complete — database saved to ${INV_OUT}/${DESIGN_NAME}_init.enc ==="
