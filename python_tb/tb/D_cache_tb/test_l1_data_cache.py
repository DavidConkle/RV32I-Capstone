import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, Timer, ReadOnly

BLOCK_SIZE = 16
CLK_PERIOD_NS = 10
DEFAULT_MEM_DELAY = 6 # worst case 6 cycle delay
MAX_WAIT_CYCLES = 50

class MemoryModel:
    # Fake memory for sake of testbench
    
    def __init__(self, dut, latency = DEFAULT_MEM_DELAY):
        self.dut = dut
        self.latency = latency
        self.requests = []          # Refill addresses 
        self.writes = []            # Writeback addresses
        self.blocks = {}            # Stored block data, indexed by block starting address

    # Mem data is address of memory block
    def make_block(self, addr):
        base = addr & ~(BLOCK_SIZE - 1)
        block = 0

        # Repeat for number of words in block
        for i in range(BLOCK_SIZE // 4):
            # Ensures block is 128 bits, creates in 32 bit sections
            word = (base + 4 * i) & 0xFFFFFFFF
            positioned_word = word << (i * 32)
            block += positioned_word
        return block

    # responds when cache requests memory, simulates latency, and returns data for requested address
    async def run(self):
        dut = self.dut

        while True:
            await RisingEdge(dut.clk)
            await ReadOnly()

            if dut.mem_req.value == 1:
                addr = int(dut.mem_addr.value)
                is_write = int(dut.mem_write.value)
                
                if is_write:
                    write_data = int(dut.mem_wdata.value)
                    self.writes.append(addr)
                else:
                    self.requests.append(addr)
                
                # Simulated memory delay
                for _ in range(self.latency):
                    await RisingEdge(dut.clk)

                await FallingEdge(dut.clk)

                if is_write:
                    # save the dirty block
                    self.blocks[addr] = write_data
                else:
                    # create initial data if new 
                    if addr not in self.blocks:
                        self.blocks[addr] = self.make_block(addr)
                    dut.mem_data.value = self.blocks[addr]

                dut.mem_ready.value = 1

                # keep mem ready high for for rising edge
                await RisingEdge(dut.clk)
                await FallingEdge(dut.clk)
                dut.mem_ready.value = 0

# Helper function to setup entire testbench, returns memory model for handling requests 
async def setup(dut, first_addr, latency=DEFAULT_MEM_DELAY):
    # Start clk, reset cache, start memory model
    cocotb.start_soon(Clock(dut.clk, CLK_PERIOD_NS, unit="ns").start())

    dut.rst_n.value = 0

    # Initialize CPU inputs with no active memory requests
    dut.cpu_addr.value = first_addr
    dut.cpu_write.value = 0
    dut.cpu_wdata.value = 0
    dut.funct3.value = 0b010
    dut.mem_access.value = 0

    dut.mem_ready.value = 0
    dut.mem_data.value = 0

    for _ in range(3):
        await RisingEdge(dut.clk)

    await FallingEdge(dut.clk)

    # Create memory model and start it
    mem = MemoryModel(dut, latency)
    cocotb.start_soon(mem.run())

    dut.rst_n.value = 1
    return mem

# Helper function to read data from cache, returns data and number of cycles waited for cache hit
async def read_data(dut, addr, funct3=0b010, max_cycles=MAX_WAIT_CYCLES):
    # Set inputs before the next rising edge
    await FallingEdge(dut.clk)
    dut.cpu_addr.value = addr
    dut.mem_access.value = 1
    dut.cpu_write.value = 0
    dut.funct3.value = funct3

    for cycle in range(max_cycles):
        await RisingEdge(dut.clk)
        await ReadOnly()
        if dut.cache_hit.value == 1:
            result = int(dut.cpu_rdata.value)

            await FallingEdge(dut.clk)
            dut.mem_access.value = 0
            return result, cycle
        
        assert int(dut.cpu_rdata.value) == 0
    # end request if no cache hit after max_cycles
    await FallingEdge(dut.clk)
    dut.mem_access.value = 0
    raise AssertionError(f"Timeout waiting for cache hit for addr {addr:#010x}")

# Helper function to store data in cache, returns data and number of cycles waited
async def write_data(dut, addr, data, funct3=0b010, max_cycles=MAX_WAIT_CYCLES):
    # Set inputs before the next rising edge
    await FallingEdge(dut.clk)
    dut.cpu_addr.value = addr
    dut.cpu_wdata.value = data
    dut.cpu_write.value = 1
    dut.funct3.value = funct3
    dut.mem_access.value = 1   

    for cycle in range(max_cycles):
        # Check if cache can accept the store
        await ReadOnly()

        if dut.cache_hit.value == 1:
            # store on next rising edge
            await RisingEdge(dut.clk)

            await FallingEdge(dut.clk)
            dut.mem_access.value = 0
            dut.cpu_write.value = 0
            return cycle
        
        # wait one cycle and check again
        await RisingEdge(dut.clk)
        await FallingEdge(dut.clk)

    dut.mem_access.value = 0
    dut.cpu_write.value = 0
    raise AssertionError(f"Timeout waiting to store at addr {addr:#010x}")


@cocotb.test()
async def test_miss_then_hit(dut):
    # await forces program to wait until a value is returned
    mem = await setup(dut, first_addr=0xC)

    data, cycles = await read_data(dut, 0xC)
    
    assert data == 0xC, f"Expected data 0xC, got {data:#010x}"
    assert cycles >= mem.latency, f"Expected at least {mem.latency} cycles for miss"
    assert mem.requests == [0x0], f"Expected memory request for 0x0, got {mem.requests}"

    # first four addresses should be loaded
    for addr in (0x0, 0x4, 0x8, 0xC):
        data, cycles = await read_data(dut, addr)
        assert data == addr, f"Expected data {addr:#010x}, got {data:#010x}"
        assert cycles == 0, f"Expected 0 cycles for hit, got {cycles}"
    assert mem.requests == [0x0], f"Expected no additional memory requests, got {mem.requests}"


@cocotb.test()
async def test_index_replace(dut):
    mem = await setup(dut, first_addr=0xC)

    # Same as first test, need to fill cache index with initial data
    data, cycles = await read_data(dut, 0xC)

    # Initial cache fill
    assert data == 0xC, f"Expected data 0xC, got {data:#010x}"
    assert cycles >= mem.latency, f"Expected at least {mem.latency} cycles for miss"
    assert mem.requests == [0x0], f"Expected memory request for 0x0, got {mem.requests}"

    # Stored in same index, different tag, should be miss
    data, cycles = await read_data(dut, 0xA000000C)

    assert data == 0xA000000C, f"Expected data 0xA000000C, got {data:#010x}"
    assert cycles >= mem.latency, f"Expected at least {mem.latency} cycles for miss"
    assert mem.requests == [0x0, 0xA0000000], f"Expected memory request for 0xA0000000, got {mem.requests}"

    for addr in (0xA0000000, 0xA0000004, 0xA0000008, 0xA000000C):
        data, cycles = await read_data(dut, addr)
        assert data == addr, f"Expected data {addr:#010x}, got {data:#010x}"
        assert cycles == 0, f"Expected 0 cycles for hit, got {cycles}"
    assert mem.requests == [0x0, 0xA0000000], f"Expected no additional memory requests, got {mem.requests}"


@cocotb.test()
async def test_multiple_blocks(dut):
    mem = await setup(dut, first_addr=0x0)

    data, cycles = await read_data(dut, 0x0)

    # Initial cache fill
    assert data == 0x0, f"Expected data 0x0, got {data:#010x}"
    assert cycles >= mem.latency, f"Expected at least {mem.latency} cycles for miss"
    assert mem.requests == [0x0], f"Expected memory request for 0x0, got {mem.requests}"

    for addr in (0x0, 0x4, 0x8, 0xC, 0x10, 0x14, 0x20):
        data, cycles = await read_data(dut, addr)
        assert data == addr, f"Expected data {addr:#010x}, got {data:#010x}"

    
    assert mem.requests == [0x0, 0x10, 0x20], f"Expected three blocks requests, got {mem.requests}"


@cocotb.test()
async def test_store_hit(dut): 
    mem = await setup(dut, first_addr=0xC)

    data, _ = await read_data(dut, 0xC)
    assert data == 0xC, f"Expected data 0xC, got {data:#010x}"

    await write_data(dut, 0xC, 0x12345678)

    data, _ = await read_data(dut, 0xC)
    assert data == 0x12345678, f"Expected data 0x12345678, got {data:#010x}"

    assert mem.requests == [0x0], f"Expected memory request for 0x0, got {mem.requests}"
    assert mem.writes == [], f"Expected no writes, got {mem.writes}"
    assert mem.blocks[0x0] == mem.make_block(0x0), f"Expected block at 0x0 to be 0x0, got {mem.blocks[0x0]:#010x}"


# =============================================================================
# Additional coverage: store-miss write-allocate, dirty-eviction write-back,
# sub-word (SB/SH) stores, and the idle/no-request case. These exercise RTL
# paths (WRITEBACK state, write-allocate, byte-lane selects) that the original
# four tests never hit.
# =============================================================================

@cocotb.test()
async def test_store_miss(dut):
    mem = await setup(dut, first_addr=0xC)

    # Store to a block that is not in cache yet
    cycles = await write_data(dut, 0xC, 0x12345678)

    assert cycles >= mem.latency, f"Expected at least {mem.latency} cycles for miss"
    assert mem.requests == [0x0], f"Expected memory request for 0x0, got {mem.requests}"

    # Block should be loaded and the store should be applied
    data, cycles = await read_data(dut, 0xC)
    assert data == 0x12345678, f"Expected data 0x12345678, got {data:#010x}"
    assert cycles == 0, f"Expected 0 cycles for hit, got {cycles}"

    # Other words in the block should stay unchanged
    for addr in (0x0, 0x4, 0x8):
        data, cycles = await read_data(dut, addr)
        assert data == addr, f"Expected data {addr:#010x}, got {data:#010x}"

    assert mem.requests == [0x0], f"Expected no additional memory requests, got {mem.requests}"
    assert mem.writes == [], f"Expected no writebacks, got {mem.writes}"


@cocotb.test()
async def test_dirty_eviction(dut):
    mem = await setup(dut, first_addr=0xC)

    # Load block and modify one word to make it dirty
    data, cycles = await read_data(dut, 0xC)
    await write_data(dut, 0xC, 0x12345678)

    assert mem.writes == [], f"Expected no writeback before eviction, got {mem.writes}"

    # Same index, different tag, should evict the dirty block
    data, cycles = await read_data(dut, 0xA000000C)

    assert data == 0xA000000C, f"Expected data 0xA000000C, got {data:#010x}"
    assert mem.writes == [0x0], f"Expected writeback for 0x0, got {mem.writes}"
    assert mem.requests == [0x0, 0xA0000000], f"Unexpected memory requests: {mem.requests}"

    # Check all four words written back to memory
    block = mem.blocks[0x0]
    for i, expected in enumerate((0x0, 0x4, 0x8, 0x12345678)):
        word = (block >> (i * 32)) & 0xFFFFFFFF
        assert word == expected, f"Expected word {expected:#010x}, got {word:#010x}"

    # Reload the old block and check that the stored value survived
    data, cycles = await read_data(dut, 0xC)

    assert data == 0x12345678, f"Expected data 0x12345678, got {data:#010x}"
    assert mem.requests == [0x0, 0xA0000000, 0x0], f"Unexpected memory requests: {mem.requests}"
    assert mem.writes == [0x0], f"Expected no additional writebacks, got {mem.writes}"


@cocotb.test()
async def test_byte_halfword_stores(dut):
    mem = await setup(dut, first_addr=0x0)

    # Load block and set the first word to a known value
    data, cycles = await read_data(dut, 0x0)
    await write_data(dut, 0x0, 0x11223344)

    # SB at byte offset 1 should only replace 0x33
    await write_data(dut, 0x1, 0xAA, funct3=0b000)

    data, cycles = await read_data(dut, 0x0)
    assert data == 0x1122AA44, f"Expected data 0x1122AA44, got {data:#010x}"

    # SH at byte offset 2 should replace the upper two bytes
    await write_data(dut, 0x2, 0xBEEF, funct3=0b001)

    data, cycles = await read_data(dut, 0x0)
    assert data == 0xBEEFAA44, f"Expected data 0xBEEFAA44, got {data:#010x}"

    # Other words in the block should stay unchanged
    for addr in (0x4, 0x8, 0xC):
        data, cycles = await read_data(dut, addr)
        assert data == addr, f"Expected data {addr:#010x}, got {data:#010x}"

    assert mem.requests == [0x0], f"Expected only initial refill, got {mem.requests}"
    assert mem.writes == [], f"Expected no writebacks, got {mem.writes}"


@cocotb.test()
async def test_no_request(dut):
    mem = await setup(dut, first_addr=0x0)

    # Change CPU inputs without making a request
    await FallingEdge(dut.clk)
    dut.mem_access.value = 0
    dut.cpu_write.value = 1
    dut.cpu_addr.value = 0x100
    dut.cpu_wdata.value = 0x12345678

    # Cache should stay idle
    for _ in range(5):
        await RisingEdge(dut.clk)
        await ReadOnly()

        assert int(dut.cache_hit.value) == 0, "Expected no cache hit without a request"
        assert int(dut.mem_req.value) == 0, "Expected no memory request"
        assert int(dut.cpu_rdata.value) == 0, "Expected zero read data"

    assert mem.requests == [], f"Expected no refills, got {mem.requests}"
    assert mem.writes == [], f"Expected no writebacks, got {mem.writes}"
