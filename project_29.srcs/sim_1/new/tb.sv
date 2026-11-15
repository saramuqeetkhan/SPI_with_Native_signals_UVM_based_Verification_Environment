`timescale 1ns/1ps

/////////////////////SPI Module

module spi (
    input clk, rst,
    input miso,
    input cs,
    output reg mosi
);

int count=0;
bit [15:0] d_reg; 
bit [7:0] d_addr;
bit [7:0] d_read;
bit [7:0] d_write;
bit [7:0] mem[31:0] = '{default:0};
typedef enum bit [2:0] {idle=0, write_data=1, get_address =2, read_data=3} operation;


operation oper= idle;

always @(posedge clk) begin
    if(rst) begin
        oper <= idle;
        count <= 0;
        mosi <= 0;
    end

    else begin
        case(oper)

            idle: begin
                count <= 0;
                mosi <= 0;
                d_reg <= 16'd0;

                if(!cs) begin
                    if(miso) 
                    oper <= write_data;
                    else
                    oper <= get_address;
                end
                else
                    oper <= idle;
            end


            write_data: begin
                if(count<16) begin
                    d_reg[count] <= miso;
                    count <= count+1;
                    oper <= write_data;

                end
                else begin
                    mem[d_reg[7:0]] <= d_reg[15:8];
                    d_write <= d_reg[15:8];
                    count<=0;
                    oper <= idle;
                    
                end
                end

            get_address: begin
                if (count<8) begin
                    d_addr[count] <= miso;
                    count <= count+1;
                    oper <= get_address;
                end
                else begin
                    count <=0;
                    d_read <= mem[d_addr];                    
                    oper <= read_data;
                end
            end

            read_data: begin
                if(count <8) begin
                    mosi <= d_read[count];
                    count <= count+1;
                    oper <= read_data;
                end
                else begin
                    count <=0;
                    oper <= idle;
                end
            end
        endcase
end
end
endmodule

////////////////////////Interface

interface spi_inf;
    logic clk;
    logic rst;
    logic mosi;
    logic miso; 
    logic cs;

endinterface


//////////////////////VERIFICATION ENVIRONMENT

`include "uvm_macros.svh"
import uvm_pkg::*;

typedef enum bit [2:0] {reset_op=0, write_op=1, read_op=2} uvm_oper;

///////////////////Transaction

class transaction extends uvm_sequence_item;
`uvm_object_utils(transaction)

    rand uvm_oper oper_mode;
    logic rst;
    rand logic [7:0] write_data;
    randc logic [7:0] address;
    logic [7:0] read_data;
    logic mosi;
    logic miso; 
    logic cs;
 

    constraint addr_c {address <=10;}

    function new(string name="transaction");
        super.new(name);
    endfunction

endclass

////////////////////SEQUENCES

class write_seq extends uvm_sequence#(transaction);
    `uvm_object_utils(write_seq)

    transaction t;

    function new(string name="write_seq");
        super.new(name);
    endfunction

    virtual task body();
    t=transaction::type_id::create("t");
    
    repeat(11) begin

        start_item(t);
        assert(t.randomize());
        t.oper_mode= write_op;
        `uvm_info("Seq", $sformatf("data_write: %0d, address: %0d", t.write_data, t.address), UVM_NONE)
        finish_item(t);
    end
    endtask

endclass

class read_seq extends uvm_sequence#(transaction);
    `uvm_object_utils(read_seq)

    transaction t;

    function new(string name="read_seq");
        super.new(name);
    endfunction

    virtual task body();
        t=transaction::type_id::create("t");
    repeat(11) begin
        start_item(t);
        assert(t.randomize());
        t.oper_mode= read_op;
        finish_item(t);
    end
    endtask

endclass


class write_read_seq extends uvm_sequence#(transaction);
    `uvm_object_utils(write_read_seq)

    transaction t;

    function new(string name="write_read_seq");
        super.new(name);
    endfunction

    virtual task body();
    t=transaction::type_id::create("t");

    repeat(11) begin

        start_item(t);
        assert(t.randomize());
        t.oper_mode= write_op;
        `uvm_info("Seq", $sformatf("data_write: %0d, address: %0d", t.write_data, t.address), UVM_NONE)
        finish_item(t);
    end

        repeat(11) begin

        start_item(t);
        assert(t.randomize());
        t.oper_mode= read_op;
        `uvm_info("Seq", $sformatf("address: %0d", t.address), UVM_NONE)
        finish_item(t);
    end
    endtask

endclass


/////////////////////DRIVER

class driver extends uvm_driver#(transaction);
    `uvm_component_utils(driver)
    transaction t;

    bit [15:0] data_w;
    bit [7:0] addr;
    bit [7:0] data_r;

    virtual spi_inf vif;

    function new(string name="driver", uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        t=transaction::type_id::create("t");
        if(!uvm_config_db#(virtual spi_inf)::get(this, "", "vif", vif))
        `uvm_error("[DRV]", "Failed to access virtual interface");
    endfunction

    task reset_operation();
        repeat(2) begin
            @(posedge vif.clk);
            vif.rst <= 1;
            vif.mosi <= 0;
            vif.cs <=1;
            `uvm_info("[DRV]", "System reset: Start of simulation", UVM_NONE)
        end
    endtask

    task write_operation();
   
        @(posedge vif.clk);
           
            vif.rst<=0;
            vif.cs <= 0;
            vif.miso <=1;
            data_w ={t.write_data, t.address};

        for(int i=0; i<16; i++) begin          
            @(posedge vif.clk);
            vif.miso <= data_w[i];
        end
         `uvm_info("[DRV]", $sformatf("Mode: %s, data_write: %0d, address: %0d", t.oper_mode.name(), t.write_data, t.address), UVM_NONE);
            vif.cs <=1;
             @(posedge vif.clk);
    endtask

    task read_operation();

        @(posedge vif.clk);
            vif.rst<=0;
            vif.cs <= 0;
            vif.miso <=0;
            addr =t.address;
            
        for(int i=0; i<8; i++) begin
            @(posedge vif.clk);
            vif.miso <= addr[i];
        end

        @(posedge vif.clk);

        for (int i=0; i<8; i++)begin
            @(posedge vif.clk);
            data_r[i] <= vif.mosi;
        end

        `uvm_info("[DRV]", $sformatf("Mode: %s, address: %0d", t.oper_mode.name(), t.address), UVM_NONE);
         vif.cs <=1;
         @(posedge vif.clk);
    endtask


    virtual task run_phase(uvm_phase phase);
            forever begin
            seq_item_port.get_next_item(t);
            if(t.oper_mode== reset_op)
            reset_operation();
            else if(t.oper_mode==write_op)
            write_operation();
            else if(t.oper_mode == read_op)
            read_operation();
            seq_item_port.item_done();
        end
    endtask
endclass

////////////////////////MONITOR

class monitor extends uvm_monitor;
    `uvm_component_utils(monitor)

    transaction t;
    virtual spi_inf vif;

    uvm_analysis_port #(transaction) send;

    bit [15:0] d_reg;
    bit [7:0] addr;
    bit [7:0] r_data;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        t= transaction::type_id::create("t");
        send= new("send", this);
        if(!uvm_config_db#(virtual spi_inf)::get(this,"", "vif", vif))
        `uvm_error("[MON]", "Failed to access virtual interface");
    endfunction


    virtual task run_phase(uvm_phase phase);

    forever begin
        @(negedge vif.cs);
 
        if(vif.rst) begin
            t.oper_mode = reset_op; 
            `uvm_info("MON", "SYSTEM RESET DETECTED", UVM_NONE);
            send.write(t);
        end

        else begin
            if(vif.miso && !vif.cs) begin
                t.oper_mode = write_op;
                @(posedge vif.clk);

                for(int j=0; j<16; j++) begin
                    @(posedge vif.clk);
                    d_reg[j] = vif.miso;
                end 

                t.address = d_reg[7:0];
                t.write_data = d_reg[15:8];

                `uvm_info("[MON]", $sformatf("Mode: %s, data_write: %0d, address: %0d", t.oper_mode.name(), t.write_data, t.address), UVM_NONE);

                send.write(t);             
            end

            else if (!vif.miso && !vif.cs) begin
                t.oper_mode = read_op;
                @(posedge vif.clk);

                for(int j=0; j<8; j++) begin
                    @(posedge vif.clk);
                    addr[j] = vif.miso;
                end

                t.address = addr; 

                @(posedge vif.clk);
                 @(posedge vif.clk);
                for(int j=0; j<8; j++) begin
                    @(posedge vif.clk);
                    r_data[j] = vif.mosi;
     
                end

                t.read_data = r_data;

                `uvm_info("[MON]", $sformatf("Mode: %s, data_read: %0d, address: %0d", t.oper_mode.name(), t.read_data, t.address), UVM_NONE);

                send.write(t);
            end
        end
    end
    endtask

endclass

///////////////////////SCOREBOARD

class scoreboard extends uvm_scoreboard;
    `uvm_component_utils(scoreboard)

    uvm_analysis_imp #(transaction, scoreboard) rec;

    bit [7:0] arr[32];
    bit [7:0] data_rd;
    bit [7:0] add;

    function new(string name="scoreboard", uvm_component parent);
        super.new(name, parent);
        foreach (arr[i]) begin
        arr[i] = 32'd0;
        end
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        rec= new("rec", this);
    endfunction

    virtual function void write(transaction t);
        if (t.oper_mode==reset_op) begin
        `uvm_info("[SCO]","System reset done", UVM_NONE);
        end
        
        else if (t.oper_mode==write_op) begin 
            arr[t.address] = t.write_data; 
            `uvm_info("[SCO]", $sformatf("Mode: %s, Data_written: %d, stored at Address: %0d, arr[t.address]: %0d", t.oper_mode.name(), t.write_data, t.address, arr[t.address]), UVM_NONE)
        end

        else if (t.oper_mode == read_op) begin
            data_rd= arr[t.address];
            `uvm_info("[SCO]", $sformatf("Mode: %s, Data_read: %d, from Address: %0d, arr[t.address]: %0d", t.oper_mode.name(), t.read_data, t.address, arr[t.address]), UVM_NONE)
            if(t.read_data==data_rd)
                `uvm_info("[SCO]", "Test Passed", UVM_NONE)
                else
                `uvm_info("[SCO]", "Test Failed", UVM_NONE)
        end
        $display("-----------------------------------------------");
    endfunction
endclass

//////////////////////AGENT

class agent extends uvm_agent;
    `uvm_component_utils(agent)

    uvm_sequencer#(transaction) seqr;
    driver drv;
    monitor mon;

    function new(string name="agent", uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        seqr= uvm_sequencer#(transaction)::type_id::create("seqr", this);
        drv= driver::type_id::create("drv", this);
        mon= monitor::type_id::create("mon", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        drv.seq_item_port.connect(seqr.seq_item_export);
    endfunction
endclass


//////////////////////////ENVIRONMENT

class environment extends uvm_env;
    `uvm_component_utils(environment)

    agent agt;
    scoreboard sco;

    function new(string name="environment", uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agt= agent::type_id::create("agt", this);
        sco= scoreboard::type_id::create("sco", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        agt.mon.send.connect(sco.rec);
    endfunction
endclass


/////////////////TEST

class test extends uvm_test;
    `uvm_component_utils(test);

    environment env;

    write_seq wr_seq;
    read_seq rd_seq;
    write_read_seq wr_rd_seq;

    function new(string name="test", uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env= environment::type_id::create("env", this);

        wr_seq= write_seq::type_id::create("wr_seq");
        rd_seq= read_seq::type_id::create("rd_seq");
    endfunction

    virtual task run_phase(uvm_phase phase);
        phase.raise_objection(this);

        wr_seq.start(env.agt.seqr);
        rd_seq.start(env.agt.seqr);
        #50;
        phase.drop_objection(this);
    endtask

endclass

////////////////////////Module TestBench

module tb;

    spi_inf inf();
    spi spi_dut(.clk(inf.clk), .rst(inf.rst), 
    .miso(inf.miso), .mosi(inf.mosi), .cs(inf.cs));

    initial begin
        inf.clk <=0;
    end


always #10 inf.clk = ~inf.clk;


initial begin
    uvm_config_db#(virtual spi_inf)::set(null, "*", "vif", inf);
    run_test("test");
end

initial begin
    $dumpfile("dump.vcd");
    $dumpvars;
end

endmodule