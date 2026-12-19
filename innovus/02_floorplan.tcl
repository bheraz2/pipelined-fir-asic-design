# =============================================================================
# File   : innovus/scripts/02_floorplan.tcl
# Purpose: Floorplan + power ring + power stripes + standard-cell rows
#
# Run    : innovus -batch -files innovus/scripts/02_floorplan.tcl \
#                  -log innovus/output/02_floorplan.log
# =============================================================================

set PROJECT_DIR  [file normalize [file join [file dirname [info script]] ../..]]
set INV_OUT      ${PROJECT_DIR}/innovus/output
set DESIGN_NAME  "fir4"

# ─── Restore previous database (only when run standalone) ────────────────────
# In run_all.tcl the design is already in memory from 01_init; skip restore.
if {[catch {dbGet top.name} top] || $top ne ${DESIGN_NAME}} {
    restoreDesign ${INV_OUT}/${DESIGN_NAME}_init.enc ${DESIGN_NAME}
}

# ─── Pre-route RC mode (wire model for timing-driven placement) ───────────────
# The capTable is already associated with each RC corner in mmmc.tcl
# (create_rc_corner -cap_table ...); setExtractRCMode only selects the engine.
setExtractRCMode -engine preRoute

# =============================================================================
# 1. FLOORPLAN
#    fir4 is a small block (~20 FFs + combinational logic)
#    Aspect ratio 1:1 (square), 70% utilization, 2 µm core-to-IO boundary
# =============================================================================
puts "\n=== Floorplan ==="

# -r  <aspect_ratio> <utilization> <left> <bottom> <right> <top>
#     aspect 1.0, 70% utilization, 2um core-to-IO margin on all sides
floorPlan \
    -site          CoreSite \
    -coreMarginsBy die \
    -r             1.0 0.70 2.0 2.0 2.0 2.0

# ─── Snap to manufacturing grid (optional — floorPlan already snaps) ────────

# =============================================================================
# 1b. PIN PLACEMENT
#     By default Innovus clusters all unplaced ports at the lower-left corner
#     of the die, producing a pile-up that routeDesign then has to untangle
#     (often with DRC shorts and long detours). editPin spreads each logical
#     group along one side of the block so routing is short and symmetric.
#
#     Side convention (gsclib045 M2 vertical, M3 horizontal, M4 vertical):
#        LEFT   side  → horizontal metal (M3) for pin shapes
#        RIGHT  side  → horizontal metal (M3)
#        TOP    side  → vertical   metal (M4)
#        BOTTOM side  → vertical   metal (M4)
#
#     spreadType = side   → evenly distribute across the full side
#     pinWidth / pinDepth → shape of the pin rectangle in µm
# =============================================================================
puts "\n=== Pin placement ==="

# ─── Build pin lists from the current design (dynamic) ─────────────────────
# Do NOT hard-code port names: Genus `connect_scan_chains -auto_create_chains`
# can rename scan_in/scan_out to DFT_sdi_*/DFT_sdo_* when the RTL already
# drives them (e.g. `assign scan_out = 1'b0`). Querying the DB ensures every
# real top-level port gets placed — otherwise orphan ports stay at (0,0)
# and show up as "illegal" in checkPinAssignment.
set ALL_PORTS [dbGet -u top.terms.name]
puts "  Top-level ports found: [llength $ALL_PORTS]"

set LEFT_PINS  [list]
set TOP_PINS   [list]
set RIGHT_PINS [list]
set BOT_PINS   [list]

foreach p $ALL_PORTS {
    if       {$p in {clk rst_b valid_in}}                { lappend LEFT_PINS  $p
    } elseif {[regexp {^x\[[0-9]+\]$}  $p]}     { lappend TOP_PINS   $p
    } elseif {$p eq "valid_out"}                     { lappend RIGHT_PINS $p
    } elseif {[regexp {^y\[[0-9]+\]$} $p]}     { lappend RIGHT_PINS $p
    } else                                         { lappend BOT_PINS   $p }
    # Anything else (scan_*, test_mode, DFT_sdi_*, DFT_sdo_*, ...) → BOTTOM
}

puts "  LEFT   : $LEFT_PINS"
puts "  TOP    : [llength $TOP_PINS] x bits"
puts "  RIGHT  : [llength $RIGHT_PINS] valid_out + count bits"
puts "  BOTTOM : $BOT_PINS"

# ─── Place each group along its side ────────────────────────────────────────
# Enable batch mode + track snapping so pin centres land on the routing grid.
# Without -snap: pin edges are placed at arbitrary µm coordinates (e.g. y=4.47
# on a 0.2 µm track grid) and checkPinAssignment flags them as "illegal".
#
# pinWidth = 0.14 µm  (~2x the Metal3/Metal4 min width 0.08 µm — leaves room
#                      for a via and for track-to-track spacing)
# pinDepth = 2.5  µm  (must exceed the floorplan margin — 2.09 µm in our
#                      floorplan, see log: "Adjusting coreMargin ... 2.09").
#                      A pin rectangle shorter than the margin sits entirely
#                      in the non-routable gutter between die edge and core
#                      boundary; checkPinAssignment flags those as "illegal"
#                      because the router has nowhere to attach. Extending
#                      to 2.5 µm guarantees the pin reaches into the core.
setPinAssignMode -pinEditInBatch true

# ─── Spread pins along each side, keeping clear of the corners ─────────────
# Innovus 25.x editPin does NOT accept -spreadBoundary (confirmed by the
# usage string it prints on error). The supported primitives are
#   -spreadType SIDE | RANGE | CENTER | EDGE | START
#   -offsetStart <float>   (µm clearance from the "start" end of the side)
#   -offsetEnd   <float>   (µm clearance from the "end"   end of the side)
# Use SIDE + offsetStart/offsetEnd to push pin centres 1.5 µm away from
# both corners - that is exactly what the core-interior range was meant
# to accomplish, without needing dbGet/get_db core-bbox queries that
# differ in shape across releases.
# Pack the pins into the 1/4 zone of each edge (centred on 25% of the
# edge length) so the CENTRE of every edge stays clear for the Metal4
# vertical power stripe that addStripe drops near die_width/2. Metal4
# stripe + Metal4 TOP/BOTTOM pins at the same X would collide; putting
# the pins at x ~= die_width/4 leaves die_width*[0.5 - epsilon, 1]
# wide open for the stripe.
#
# -spreadType range with -start/-end is the 25.x-supported way to give
# editPin an explicit span (the old -spreadBoundary flag does not exist
# in 25.x). -start / -end are the two endpoints of the line along which
# pins are distributed.
#
# Geometry: die runs (0,0) -> (20.4, 17.86) per the floorPlan log.
#   1/4 along X = 5.10   -> TOP / BOTTOM clusters
#   1/4 along Y = 4.465  -> LEFT / RIGHT clusters
#   spread half-width  = max(1.5, 0.25 * pin_count) um
# Y_MAX / X_MAX read from dbGet so the numbers track any floorPlan
# resize.
set DIE      [dbGet top.fPlan.box]
set DIE_FLAT [concat {*}$DIE]
set DX1 [lindex $DIE_FLAT 0] ; set DY1 [lindex $DIE_FLAT 1]
set DX2 [lindex $DIE_FLAT 2] ; set DY2 [lindex $DIE_FLAT 3]

set QUARTER_X  [expr {$DX1 + ($DX2 - $DX1) / 4.0}]
set QUARTER_Y  [expr {$DY1 + ($DY2 - $DY1) / 4.0}]

proc _half_span {n} { expr {max(1.5, 0.25 * $n)} }

set LEFT_HALF   [_half_span [llength $LEFT_PINS]]
set RIGHT_HALF  [_half_span [llength $RIGHT_PINS]]
set TOP_HALF    [_half_span [llength $TOP_PINS]]
set BOT_HALF    [_half_span [llength $BOT_PINS]]

proc _place_range {pins side layer dir x1 y1 x2 y2} {
    if {[llength $pins] == 0} { return }
    editPin -pin $pins -side $side -layer $layer      \
            -spreadType range -spreadDirection $dir   \
            -start [list $x1 $y1] -end [list $x2 $y2] \
            -snap TRACK                               \
            -pinWidth 0.14 -pinDepth 2.50
}

# LEFT edge: x = die_left, y centred on QUARTER_Y
_place_range $LEFT_PINS  LEFT  3 clockwise \
             $DX1 [expr {$QUARTER_Y - $LEFT_HALF}] \
             $DX1 [expr {$QUARTER_Y + $LEFT_HALF}]

# RIGHT edge: x = die_right, y centred on QUARTER_Y
_place_range $RIGHT_PINS RIGHT 3 counterclockwise \
             $DX2 [expr {$QUARTER_Y - $RIGHT_HALF}] \
             $DX2 [expr {$QUARTER_Y + $RIGHT_HALF}]

# TOP edge: y = die_top, x centred on QUARTER_X
_place_range $TOP_PINS   TOP   4 clockwise \
             [expr {$QUARTER_X - $TOP_HALF}] $DY2 \
             [expr {$QUARTER_X + $TOP_HALF}] $DY2

# BOTTOM edge: y = die_bot, x centred on QUARTER_X
_place_range $BOT_PINS   BOTTOM 4 counterclockwise \
             [expr {$QUARTER_X - $BOT_HALF}] $DY1 \
             [expr {$QUARTER_X + $BOT_HALF}] $DY1

puts "  Pin clusters centred on 1/4 edge: x=$QUARTER_X, y=$QUARTER_Y"

# ─── Safety net: sweep any still-unplaced port onto the bottom side ─────────
# If any port was created after the dynamic classification (shouldn't happen,
# but defensive) it would remain at pStatus=unplaced. Uses get_db (which
# supports -quiet) instead of dbGet (which does not, in Innovus 25.x).
set UNPLACED [list]
if {[catch {
    foreach p $ALL_PORTS {
        set term [get_db -quiet [get_db ports] .name==$p]
        if {$term eq ""} { continue }
        if {[get_db $term .place_status] eq "unplaced"} { lappend UNPLACED $p }
    }
} err]} {
    puts "  NOTE: skipping orphan-port sweep (get_db query failed: $err)"
}
if {[llength $UNPLACED] > 0} {
    puts "  WARNING: sweeping [llength $UNPLACED] orphan port(s) to BOTTOM: $UNPLACED"
    _place_side $UNPLACED BOTTOM 4 clockwise
}

# Flush the batched editPin commands
setPinAssignMode -pinEditInBatch false

# ─── Sanity-check pin placement ─────────────────────────────────────────────
# checkPinAssignment reports any port still sitting at (0,0) which would mean
# editPin failed (bad port name, wrong side, or pin not in top cell).
checkPinAssignment > ${INV_OUT}/${DESIGN_NAME}_pin_check.rpt
puts "  Pin check : ${INV_OUT}/${DESIGN_NAME}_pin_check.rpt"

# =============================================================================
# 2. POWER PLANNING
#    VDD / VSS ring around the core + vertical/horizontal stripes on M3/M4
# =============================================================================
puts "\n=== Power Planning ==="

# ─── Create power/ground nets and connect cell PG pins ───────────────────────
# Synthesis netlist does not declare VDD/VSS. addNet creates them, then
# globalNetConnect hooks every std-cell PG pin to the appropriate net.
addNet -power  VDD
addNet -ground VSS
globalNetConnect VDD -type pgpin -pin VDD -inst * -override
globalNetConnect VSS -type pgpin -pin VSS -inst * -override

# ─── Core power ring (Metal3 horizontal, Metal4 vertical) ───────────────────
# gsclib045_tech.lef names layers Metal1..Metal11 -- "M3"/"M4" does NOT
# match any layer and causes addRing to silently skip (IMPPP-220, IMPPP-4051)
# leaving VDD/VSS without rings and downstream stripes dangling.
#
# Ring budget per side: offset + width + spacing + width
#   0.3 + 0.4 + 0.2 + 0.4 = 1.3 µm  (fits inside the 2.0 µm floorplan margin)
addRing \
    -nets           {VDD VSS} \
    -type           core_rings \
    -layer_top      Metal3 \
    -layer_bottom   Metal3 \
    -layer_left     Metal4 \
    -layer_right    Metal4 \
    -width          0.4 \
    -spacing        0.2 \
    -offset         0.3 \
    -center         0

# ─── Power stripes (Metal4 vertical, down the centre) ───────────────────────
# A single VDD/VSS pair near x = die_width/2 is enough for this small core.
# Pins are pushed into the 1/4 zone of each edge (see editPin block above)
# so the centre is clear for the stripe to pass through without colliding
# with Metal4 top/bottom pins.
addStripe \
    -nets                {VDD VSS} \
    -layer               Metal4 \
    -direction           vertical \
    -width               0.4 \
    -spacing             0.2 \
    -set_to_set_distance 8.0 \
    -switch_layer_over_obs false \
    -max_same_layer_jog_length 2

# ─── Connect power stripes to ring ────────────────────────────────────────────
sroute \
    -nets           {VDD VSS} \
    -connect        {corePin padPin padRing floatingStripe} \
    -layerChangeRange {Metal1 Metal5}

# =============================================================================
# 3. STANDARD CELL ROW VERIFICATION
# =============================================================================
puts "\n=== Verifying rows ==="
verifyPowerDomain

# ─── Report floorplan area ────────────────────────────────────────────────────
puts "\n=== Floorplan summary ==="
summaryReport -noHtml -outfile ${INV_OUT}/${DESIGN_NAME}_floorplan_summary.rpt

# ─── Save ─────────────────────────────────────────────────────────────────────
saveDesign ${INV_OUT}/${DESIGN_NAME}_floorplan.enc

puts "\n=== 02_floorplan.tcl complete ==="
