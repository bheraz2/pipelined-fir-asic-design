# =============================================================================
# File   : innovus/scripts/05_route.tcl
# Purpose: Global + detail routing + post-route optimization
#          Fills filler cells, runs DRC/LVS checks
#
# Run    : innovus -batch -files innovus/scripts/05_route.tcl \
#                  -log innovus/output/05_route.log
# =============================================================================

set PROJECT_DIR  [file normalize [file join [file dirname [info script]] ../..]]
set INV_OUT      ${PROJECT_DIR}/innovus/output
set DESIGN_NAME  "fir4"

# ─── Restore CTS database ─────────────────────────────────────────────────────
if {[catch {dbGet top.name} top] || $top ne ${DESIGN_NAME}} {
    restoreDesign ${INV_OUT}/${DESIGN_NAME}_cts.enc ${DESIGN_NAME}
}

# =============================================================================
# 1. PRE-ROUTE SETUP
# =============================================================================
puts "\n=== Pre-Route Setup ==="

# setRouteMode in 25.x only covers early-global-route options; detail-route
# options use the set_db route_design_* attribute namespace.
set_db route_design_with_timing_driven true
set_db route_design_with_si_driven     true
# gpdk045 has 11 routing layers. The tech LEF declares Metal7-11 as
# preferred routing layers. If top_routing_layer < 7 and routing effort
# is medium/high, the router errors with NRDB-2276 ("preferred routing
# layers are Metal7 and Metal11"). Set top to 10 (reserve Metal11 for
# global power / RDL).
set_db route_design_top_routing_layer    10
set_db route_design_bottom_routing_layer 1

# =============================================================================
# 2. ROUTE (global + detail — single command in 25.x)
# =============================================================================
puts "\n=== Routing ==="
routeDesign

# =============================================================================
# 4. POST-ROUTE OPTIMIZATION
#    Fix setup / hold / DRV after routing (with actual parasitics)
# =============================================================================
puts "\n=== Post-Route Optimization ==="

# AAE-SI opt (enabled by route_design_with_si_driven) requires OCV mode.
setAnalysisMode -analysisType onChipVariation

setOptMode \
    -holdTargetSlack        0.0   \
    -setupTargetSlack       0.0   \
    -effortLevel            high

optDesign -postRoute
optDesign -postRoute -hold

# =============================================================================
# 5. FILLER CELL INSERTION
#    Fill gaps between standard cells for DRC compliance
# =============================================================================
puts "\n=== Inserting Filler Cells ==="

# Cell names from gsclib045_macro.lef: FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1
addFiller \
    -cell  {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} \
    -prefix FILLER

# =============================================================================
# 6. DRC / CONNECTIVITY CHECKS
# =============================================================================
puts "\n=== Running DRC and Connectivity Checks ==="

verifyGeometry  -error 1000 \
                -report ${INV_OUT}/${DESIGN_NAME}_drc.rpt

verifyConnectivity -type all \
                > ${INV_OUT}/${DESIGN_NAME}_connectivity.rpt

# =============================================================================
# 6b. PROCESS-ANTENNA CHECK
#     Long metal paths connected to gates before vias to higher layers can
#     trap process-etch charge and damage the gate oxide. Antenna rules in
#     the LEF limit the metal-to-gate area ratio per layer. verify_process
#     _antenna runs the check against the rules Innovus parsed from the
#     technology LEF; write result to fir4_antenna.rpt.
# =============================================================================
puts "\n=== Process-Antenna Check ==="

# Innovus 25.x: option is -error <int> (not -error_limit). -report takes
# the output file path. See usage in the log when either is mis-typed.
verify_process_antenna \
    -report ${INV_OUT}/${DESIGN_NAME}_antenna.rpt \
    -error  1000

puts "  Antenna : ${INV_OUT}/${DESIGN_NAME}_antenna.rpt"

# =============================================================================
# 7. REPORTS
# =============================================================================
puts "\n=== Route Reports ==="

report_timing  -max_paths 10 \
               > ${INV_OUT}/${DESIGN_NAME}_route_timing.rpt

summaryReport -noHtml -outfile ${INV_OUT}/${DESIGN_NAME}_route_area.rpt

summaryReport -noHtml -outfile ${INV_OUT}/${DESIGN_NAME}_route_summary.rpt

puts "  Timing       : ${INV_OUT}/${DESIGN_NAME}_route_timing.rpt"
puts "  Area         : ${INV_OUT}/${DESIGN_NAME}_route_area.rpt"
puts "  Route summary: ${INV_OUT}/${DESIGN_NAME}_route_summary.rpt"
puts "  DRC          : ${INV_OUT}/${DESIGN_NAME}_drc.rpt"
puts "  Connectivity : ${INV_OUT}/${DESIGN_NAME}_connectivity.rpt"
puts "  Antenna      : ${INV_OUT}/${DESIGN_NAME}_antenna.rpt"

# ─── Save ─────────────────────────────────────────────────────────────────────
saveDesign ${INV_OUT}/${DESIGN_NAME}_route.enc

puts "\n=== 05_route.tcl complete ==="
