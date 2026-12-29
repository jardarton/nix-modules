"""Exercise the angr stack without external binaries or network access."""

import angr
import archinfo
import cle
import pyvex
from angr import claripy, rustylib

# Importing generated protobuf code validates it against the runtime library.
from angr.protos import cfg_pb2, function_pb2, primitives_pb2, variables_pb2, xrefs_pb2

assert len({module.__version__ for module in (angr, archinfo, cle, pyvex)}) == 1
assert rustylib is not None
assert all((cfg_pb2, function_pb2, primitives_pb2, variables_pb2, xrefs_pb2))

# Execute only MOV EAX, 42; do not execute RET with an uninitialized stack.
project = angr.load_shellcode(bytes.fromhex("b82a000000c3"), arch="amd64")
state = project.factory.blank_state()
successors = project.factory.successors(state, num_inst=1)
assert len(successors.flat_successors) == 1
assert successors.flat_successors[0].solver.eval(successors.flat_successors[0].regs.eax) == 42

value = claripy.BVS("value", 32)
solver = claripy.Solver()
solver.add(value + 1 == 42)
assert list(solver.eval(value, 1)) == [41]
print("angr: aligned imports, Rust extension, execution, and symbolic solving passed")
