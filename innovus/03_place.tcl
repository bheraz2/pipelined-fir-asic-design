# =============================================================================
# File   : innovus/scripts/03_place.tcl
# Purpose: Standard cell placement + pre-CTS optimization
#          Includes: trial route, timing-driven placement, scan reordering
#
# Run    : innovus -batch -files innovus/scripts/03_place.tcl \
#                  -log innovus/output/03_place.log
# =============================================================================

set PROJECT_DIR  [file normalize [file join [file dirname [info script]] ../..]]
set INV_OUT      ${PROJECT_DIR}/innovus/output
set DESIGN_NAME  "fir4"

# ─── Restore floorplan database ───────────────────────────────────────────────
if {[catch {dbGet top.name} top] || $top ne ${DESIGN_NAME}} {
    restoreDesign ${INV_OUT}/${DESIGN_NAME}_floorplan.enc ${DESIGN_NAME}
}

# =============================================================================
# 1. PLACEMENT
# =============================================================================
puts "\n=== Standard Cell Placement ==="

setPlaceMode \
    -timingDriven           true   \
    -congEffort             medium \
    -checkCutSpacing        true

place_design

# =============================================================================
# 2. SCAN CHAIN REORDERING (if DFT was inserted during synthesis)
# =============================================================================
# Uncomment if scan chains are present:
# optDesign -preCTS -drv -fixHold

# =============================================================================
# 3. PRE-CTS OPTIMIZATION
#    Fix setup / DRV violations before clock tree is built
# =============================================================================
puts "\n=== Pre-CTS Optimization ==="

setOptMode -effortLevel medium

optDesign -preCTS

# =============================================================================
# 4. REPORTS
# =============================================================================
puts "\n=== Placement Reports ==="

report_timing  -max_paths 5 \
               > ${INV_OUT}/${DESIGN_NAME}_place_timing.rpt

summaryReport -noHtml -outfile ${INV_OUT}/${DESIGN_NAME}_place_area.rpt

checkPlace     > ${INV_OUT}/${DESIGN_NAME}_place_check.rpt

puts "  Timing  : ${INV_OUT}/${DESIGN_NAME}_place_timing.rpt"
puts "  Area    : ${INV_OUT}/${DESIGN_NAME}_place_area.rpt"
puts "  Check   : ${INV_OUT}/${DESIGN_NAME}_place_check.rpt"

# ─── Save ─────────────────────────────────────────────────────────────────────
saveDesign ${INV_OUT}/${DESIGN_NAME}_place.enc

puts "\n=== 03_place.tcl complete ==="
