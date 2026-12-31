# Run from Sim/Questa:  vsim -c -do run.do
transcript file simulation_transcript.txt

vlog -f files.txt +cover -covercells

# Test 1: one transaction at a time
vsim -voptargs=+acc -sv_seed random -cover work.axi_top +UVM_TESTNAME=axi_test
coverage save -onexit axi_test.ucdb
#do wave.do
run -all
quit -sim

# Test 2: reads and writes overlap (factory override of the driver)
vsim -voptargs=+acc -sv_seed random -cover work.axi_top +UVM_TESTNAME=axi_test_overlap
coverage save -onexit axi_test_overlap.ucdb
run -all
quit -sim

# Merge both runs, then write the reports
vcover merge cov.ucdb axi_test.ucdb axi_test_overlap.ucdb
vcover report -details -cvg cov.ucdb > functional_coverage.txt
vcover report -details -assert -directive cov.ucdb > assertion_report.txt
vcover report -details -instance /axi_top/dut -codeAll cov.ucdb > dut_code_coverage.txt
vcover report -details -instance /axi_top/dut/mem_inst -codeAll cov.ucdb > mem_code_coverage.txt

quit
