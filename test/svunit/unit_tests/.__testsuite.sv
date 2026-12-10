module __testsuite;
  import svunit_pkg::svunit_testsuite;

  string name = "__ts";
  svunit_testsuite svunit_ts;
  
  
  //===================================
  // These are the unit tests that we
  // want included in this testsuite
  //===================================
  wb_spi_comprehensive_unit_test wb_spi_comprehensive_ut();


  //===================================
  // Build
  //===================================
  function void build();
    wb_spi_comprehensive_ut.build();
    wb_spi_comprehensive_ut.__register_tests();
    svunit_ts = new(name);
    svunit_ts.add_testcase(wb_spi_comprehensive_ut.svunit_ut);
  endfunction


  //===================================
  // Run
  //===================================
  task run();
    svunit_ts.run();
    wb_spi_comprehensive_ut.run();
    svunit_ts.report();
  endtask

endmodule
