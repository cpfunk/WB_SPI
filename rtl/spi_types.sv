package spi_types;

  // =========================================================================
  // SPI Modes Summary
  // -------------------------------------------------------------------------
  // Mode | CPOL | CPHA | Idle Clock | Sample Edge (Latch) | Shift Edge (Drive)
  // -----+------+------+------------+---------------------+-------------------
  //   0  |  0   |  0   |    Low     | Rising  (1st edge)  | Falling (2nd edge)
  //   1  |  0   |  1   |    Low     | Falling (2nd edge)  | Rising  (1st edge)
  //   2  |  1   |  0   |    High    | Falling (1st edge)  | Rising  (2nd edge)
  //   3  |  1   |  1   |    High    | Rising  (2nd edge)  | Falling (1st edge)
  // =========================================================================

  typedef struct packed {
    logic [24:0] reserved;   // [31:7] buffer to enforce 32-bit register width
    logic        enable;     // [6]    peripheral enable (reset = 1)
    logic        frame_size; // [5]    0 = 8-bit, 1 = 16-bit frame size
    logic        order;      // [4]    0 = MSB first, 1 = LSB first
    logic        cs_out;     // [3]    when cs_manual=1, 1 pulls CS low
    logic        cs_manual;  // [2]    0 = auto CS, 1 = manual CS
    logic [1:0]  mode;       // [1:0]  SPI mode {CPOL, CPHA}
  } ctrl_r_t;

  typedef struct packed {
    logic [26:0] reserved;
    logic        rx_full;
    logic        rx_empty;
    logic        tx_full;
    logic        tx_empty;
    logic        busy;
  } status_r_t;

  typedef struct packed {
    logic [15:0] reserved;
    logic [15:0] data;
  } data_r_t;

  typedef struct packed {
    logic [15:0] reserved;
    logic [15:0] prescale;
  } pr_r_t;

  typedef struct packed {
    logic [27:0] reserved;
    logic        eot_en;
    logic        rxne_en;
    logic        txf_en;
    logic        txe_en;
  } im_r_t;

  typedef struct packed {
    logic [27:0] reserved;
    logic        eot;   // end of transmission
    logic        rxne;  // receive buffer not empty
    logic        txf;   // transmit buffer full
    logic        txe;   // transmit buffer empty
  } ris_r_t;

  typedef struct packed {
    logic [27:0] reserved;
    logic        eot;   // end of transmission
    logic        rxne;  // receive buffer not empty
    logic        txf;   // transmit buffer full
    logic        txe;   // transmit buffer empty
  } mis_r_t;

  typedef struct packed {
    logic [27:0] reserved;
    logic        eot;   // end of transmission
    logic        rxne;  // receive buffer not empty
    logic        txf;   // transmit buffer full
    logic        txe;   // transmit buffer empty
  } ic_r_t;

  typedef struct packed {
    logic [30:0] reserved;
    logic        en;
  } gclk_r_t;

  typedef struct {
    ctrl_r_t   ctrl;     // 0x00
    status_r_t status;   // 0x04
    data_r_t   data;     // 0x08
    pr_r_t     prescale; // 0x0C
    im_r_t     im;       // 0x10
    ris_r_t    ris;      // 0x14
    mis_r_t    mis;      // 0x18
    ic_r_t     ic;       // 0x1C
    gclk_r_t   gclk;     // 0x20
  } t_spi_csr_data;

endpackage