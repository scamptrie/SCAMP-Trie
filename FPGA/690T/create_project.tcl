# Recreate the SCAMP-Trie 690T project. An optional argument sets its output directory.
set project_name scamp_trie_690t
set part xc7vx690tffg1927-2
set clock_constraint {create_clock -period 4.000 -name clk -waveform {0.000 2.000} -add [get_ports clk]}

if {$argc > 1} {
    error "Usage: vivado -mode batch -source create_project.tcl -tclargs <output_directory>"
}
set rtl_dir [file join [file dirname [file normalize [info script]]] rtl]
set project_dir [file normalize $project_name]
if {$argc == 1} {
    set project_dir [file normalize [lindex $argv 0]]
}
set xpr [file join $project_dir "$project_name.xpr"]
if {[file exists $xpr]} {
    error "Project already exists at $xpr. Open it or choose another output directory."
}

# Import the design sources so the generated project can be moved on its own.
set rtl_files {}
foreach name {
    bitmask_low bram_hash bram_nexthop bram_nh_bitmap bram_node hash_lookup
    mask_generator nexthop_lookup node_lookup_stage popcount route top
} {
    set source_file [file join $rtl_dir "$name.sv"]
    if {![file isfile $source_file]} {
        error "Missing design source: $source_file"
    }
    lappend rtl_files $source_file
}
create_project $project_name $project_dir -part $part
import_files -fileset sources_1 -norecurse $rtl_files
set_property top route [get_filesets sources_1]
set_property top_auto_set 0 [get_filesets sources_1]
update_compile_order -fileset sources_1

# Keep the target clock with the generated project for synthesis and implementation.
set xdc_dir [file join $project_dir "$project_name.srcs" constrs_1 new]
file mkdir $xdc_dir
set xdc [file join $xdc_dir clock.xdc]
set channel [open $xdc {WRONLY CREAT EXCL}]
puts $channel $clock_constraint
close $channel
add_files -fileset constrs_1 -norecurse [list $xdc]

set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
set_property strategy Performance_ExplorePostRoutePhysOpt [get_runs impl_1]
puts "Created $xpr"
