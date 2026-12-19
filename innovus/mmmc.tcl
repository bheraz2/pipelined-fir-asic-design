# =============================================================================
# File   : innovus/scripts/mmmc.tcl
# Purpose: Multi-Mode Multi-Corner (MMMC) view definitions
#
# Library corners:
#   slow_vdd1v0_basicCells.lib  -- slow / worst-case  -> setup analysis
#   fast_vdd1v0_basicCells.lib  -- fast / best-case   -> hold  analysis
#
# RC extraction:
#   Pre-route  (placement):  capTbl   -- fast estimation for timing-driven place
#   Post-route (signoff):    QRC .tch -- Quantus accurate parasitic extraction
#
# Both RC corners use the same QRC tech file; temperature drives the
# wire resistance difference (125C worst, -40C best).
# =============================================================================

# ─── Paths ───────────────────────────────────────────────────────────────────
# When sourced from 01_init.tcl, PROJECT_DIR is already set.
# When run standalone, compute it from this file's location.
if {![info exists PROJECT_DIR]} {
    set PROJECT_DIR [file normalize [file join [file dirname [info script]] ../..]]
}
set LIB_DIR  ${PROJECT_DIR}/lib
set CAP_DIR  ${PROJECT_DIR}/captable
set QRC_DIR  ${PROJECT_DIR}/QRC_Tech
set SYN_OUT  ${PROJECT_DIR}/output
set DESIGN_NAME "fir4"

set CAP_TABLE    ${CAP_DIR}/cln28hpl_1p10m+alrdl_5x2yu2yz_typical.capTbl
set QRC_TECH     ${QRC_DIR}/gpdk045.tch

# ─── Library sets ─────────────────────────────────────────────────────────────
# Each library_set lists EVERY .lib the corner needs: basic cells + multibit DFFs.
# Mixing partial library sets across corners causes TIMING-9130 "unmatched cell"
# warnings during optDesign.
create_library_set \
    -name libs_slow \
    -timing [list \
        ${LIB_DIR}/slow_vdd1v0_basicCells.lib    \
        ${LIB_DIR}/slow_vdd1v0_multibitsDFF.lib  \
    ]

create_library_set \
    -name libs_fast \
    -timing [list \
        ${LIB_DIR}/fast_vdd1v0_basicCells.lib    \
        ${LIB_DIR}/fast_vdd1v0_multibitsDFF.lib  \
    ]

# ─── RC corners ───────────────────────────────────────────────────────────────
# qx_tech_file  : QRC Quantus tech file for accurate post-route extraction
# cap_table     : capTbl used only for pre-route estimation (set in 02_floorplan)
# temperature   : wire resistance scales with temperature even with same capTbl
create_rc_corner \
    -name          rc_worst \
    -qx_tech_file  ${QRC_TECH} \
    -cap_table     ${CAP_TABLE} \
    -temperature   125

create_rc_corner \
    -name          rc_best \
    -qx_tech_file  ${QRC_TECH} \
    -cap_table     ${CAP_TABLE} \
    -temperature   -40

# ─── Constraint mode ──────────────────────────────────────────────────────────
create_constraint_mode \
    -name      func_mode \
    -sdc_files [list ${SYN_OUT}/${DESIGN_NAME}_out.sdc]

# ─── Delay corners ────────────────────────────────────────────────────────────
# Pure MMMC-1: pass -library_sets directly — no create_timing_condition needed.
# Mixing create_library_set (MMMC-1) with create_timing_condition (MMMC-2) is
# not allowed and causes TCLCMD-992 in Innovus 25.x.
create_delay_corner \
    -name          dc_setup \
    -library_set   libs_slow \
    -rc_corner     rc_worst

create_delay_corner \
    -name          dc_hold \
    -library_set   libs_fast \
    -rc_corner     rc_best

# ─── Analysis views ───────────────────────────────────────────────────────────
create_analysis_view \
    -name             view_setup \
    -constraint_mode  func_mode  \
    -delay_corner     dc_setup

create_analysis_view \
    -name             view_hold  \
    -constraint_mode  func_mode  \
    -delay_corner     dc_hold

# ─── Activate views (runs during init_design → triggers .lib loading) ────────
# When this file is loaded via init_mmmc_file, we are inside init_design's
# MMMC phase — the one place set_analysis_view is legal BEFORE the design is
# fully initialized. Without this call, init_design has no active view and
# skips every library set ("Created 0 new cells from 0 timing libraries").
set_analysis_view \
    -setup [list view_setup] \
    -hold  [list view_hold]

puts "\n\[mmmc.tcl\] MMMC objects created"
puts "  capTbl (pre-route)  : ${CAP_TABLE}"
puts "  QRC tech (signoff)  : ${QRC_TECH}"
puts "  Setup corner : dc_setup  (libs_slow / rc_worst / 125C)"
puts "  Hold  corner : dc_hold   (libs_fast / rc_best  / -40C)"
puts "  Note: set_analysis_view must be called AFTER init_design (TCLCMD-1230)\n"
