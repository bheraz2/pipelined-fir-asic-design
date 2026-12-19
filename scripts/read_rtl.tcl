# =============================================================================
# File   : scripts/read_rtl.tcl
# Purpose: Analyze (compile) and elaborate the fir4 RTL sources
# =============================================================================

set RTL_DIR ${PROJECT_DIR}/rtl

# Disable auto-ungrouping globally
catch { set_db auto_ungroup none }

puts "\n\[read_rtl.tcl\] Reading RTL from ${RTL_DIR}"

read_hdl -language sv -define DFT_INSERTION [list \
    ${RTL_DIR}/fir4.sv \
]

puts "\[read_rtl.tcl\] Elaborating ${TOP_MODULE}"
elaborate ${TOP_MODULE}

check_design -unresolved
check_design -multiple_driver

# Protect the 3 registered stage sub-modules from ungrouping.
# These modules contain flip-flops so Genus should keep them, but
# dont_touch is belt-and-braces insurance.
puts "\[read_rtl.tcl\] Applying dont_touch to pipeline stage sub-modules"
foreach inst {u_stage1 u_stage2 u_stage3} {
    catch {
        set cell [get_cells $inst]
        if {$cell ne ""} {
            set_dont_touch $cell true
            puts "  dont_touch: $inst"
        }
    }
}
foreach mod {fir4_stage1 fir4_stage2 fir4_stage3} {
    catch {
        set d [get_designs $mod]
        if {$d ne ""} {
            set_dont_touch $d true
            puts "  dont_touch design: $mod"
        }
    }
}

puts "\[read_rtl.tcl\] Elaboration and checks complete\n"
