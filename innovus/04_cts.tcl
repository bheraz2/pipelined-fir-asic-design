# =============================================================================
# File   : innovus/scripts/04_cts.tcl
# Purpose: Clock Tree Synthesis + post-CTS optimization
#          Balances clock skew, fixes setup/hold after CTS
#
# Run    : innovus -batch -files innovus/scripts/04_cts.tcl \
#                  -log innovus/output/04_cts.log
# =============================================================================

set PROJECT_DIR  [file normalize [file join [file dirname [info script]] ../..]]
set INV_OUT      ${PROJECT_DIR}/innovus/output
set DESIGN_NAME  "fir4"

# ─── Restore placement database ───────────────────────────────────────────────
if {[catch {dbGet top.name} top] || $top ne ${DESIGN_NAME}} {
    restoreDesign ${INV_OUT}/${DESIGN_NAME}_place.enc ${DESIGN_NAME}
}

# =============================================================================
# 1. CTS SPECIFICATION
#    Single clock: clk
#    Use gpdk045 CLKBUFX4 / CLKINVX4 as clock buffers
# =============================================================================
puts "\n=== Clock Tree Synthesis ==="

create_ccopt_clock_tree_spec

# ─── Override buffer/inverter cell selection for CTS ─────────────────────────
set_ccopt_property buffer_cells  {CLKBUFX2 CLKBUFX4 CLKBUFX8}
set_ccopt_property inverter_cells {CLKINVX2 CLKINVX4}

# ─── Target skew and insertion delay ─────────────────────────────────────────
set_ccopt_property target_skew             0.050   ;# 50 ps max skew
set_ccopt_property target_max_trans        0.100   ;# 100 ps max slew on clock nets

# =============================================================================
# 2. BUILD CLOCK TREE
# =============================================================================
clock_opt_design

# =============================================================================
# 3. POST-CTS OPTIMIZATION
#    Fix setup and hold violations after clock tree insertion
# =============================================================================
puts "\n=== Post-CTS Optimization ==="

setOptMode \
    -holdTargetSlack  0.0 \
    -setupTargetSlack 0.0 \
    -effortLevel      medium

optDesign -postCTS
optDesign -postCTS -hold

# =============================================================================
# 4. REPORTS
# =============================================================================
puts "\n=== CTS Reports ==="

report_timing  -max_paths 10 \
               > ${INV_OUT}/${DESIGN_NAME}_cts_timing.rpt

report_clock_timing -type summary \
               > ${INV_OUT}/${DESIGN_NAME}_cts_skew.rpt

report_ccopt_clock_trees \
               > ${INV_OUT}/${DESIGN_NAME}_cts_trees.rpt

puts "  Timing     : ${INV_OUT}/${DESIGN_NAME}_cts_timing.rpt"
puts "  Skew       : ${INV_OUT}/${DESIGN_NAME}_cts_skew.rpt"
puts "  Clock tree : ${INV_OUT}/${DESIGN_NAME}_cts_trees.rpt"

# ─── Save ─────────────────────────────────────────────────────────────────────
saveDesign ${INV_OUT}/${DESIGN_NAME}_cts.enc

puts "\n=== 04_cts.tcl complete ==="
