package spi_types;
//========================
// regfile signals
//========================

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
        logic [25:0]    reserved;
        logic           buffer;
        logic           rx_full;
        logic           rx_empty;
        logic           tx_full;
        logic           tx_empty;
        logic           busy;
    } status_r_t;

    typedef struct packed {
        logic [25:0]    reserved;   // buffer to enforce 32-bit register width
        logic           frame_size; // select between 8 (0) or 16-bit (1) transmission frame size
        logic           order;      // set 0 for MSB out first; set 0 for LSB out first
        logic           cs_out;     // when in cs manual mode, set this bit high to pull cs low
        logic           cs_manual;  // select whether cs gets pulled low automatically
        logic [1:0]     mode;       // stores SPI mode
    } ctrl_r_t;

    // data register
    typedef struct packed {
        logic [15:0]    reserved;
        logic [15:0]    data;
    } data_r_t;

    // SPI clock prescale register
    typedef struct packed {
        logic [15:0]    reserved;
        logic [15:0]    prescale;
    } prescale_r_t;

    // interrupt enable register
    typedef struct packed {
        logic           interrupt_enable;
        logic [30:0]    reserved;
    } im_r_t;
    
    // raw interrupt register
    typedef struct packed {
        logic           rxne;   // recieve buffer full
        logic           txe;    // transmit buffer empty
        logic           txf;    // transmit buffer full
        logic           eot;    // end of transmission
        logic [27:0]    reserved;
    } ris_r_t;
    
    // masked interrupt status
    typedef struct packed {
        logic           rxne;   // recieve buffer full
        logic           txe;    // transmit buffer empty
        logic           txf;    // transmit buffer full
        logic           eot;    // end of transmission
        logic [27:0]    reserved;
    } mis_r_t;

    // clear interrupt register
    typedef struct packed {
        logic           rxne;   // recieve buffer full
        logic           txe;    // transmit buffer empty
        logic           txf;    // transmit buffer full
        logic           eot;    // end of transmission
        logic [27:0]    reserved;
    } ic_r_t;

    // clock gate
    typedef struct packed {
        logic           en;
        logic [30:0]    reserved;
    } gclk_r_t;

    typedef struct {
        ctrl_r_t     ctrl;
        status_r_t   status;
        data_r_t     data;
        prescale_r_t prescale;
        im_r_t       im;
        ris_r_t      ris;
        mis_r_t      mis;
        ic_r_t       ic;
        gclk_r_t     gclk;
    } t_spi_regfile;

//========================
// SPI signals
//========================

    typedef struct packed {
        logic sclk;
        logic cs;
        logic mosi;
        logic miso;
    } t_spi_signals;

endpackage