# OSREP embeddable -m6 API

`src/pascal/osrep_m6.pas` is OSREP's long-range method (`-m6`) memory to
memory: `OsrepM6Encode` writes a standard `.osr` v7 stream (the `osrep` CLI
decodes it, and this unit decodes the CLI's), `OsrepM6Decode` writes the
original in place into a buffer of its exact size. See the unit's header
and `TOsrepM6Params`.

Build: put `src/pascal` on the unit path (`-Fu`) and `obj` on the object
path (`-Fo`), the same for every target: the units pick the objects of the
target they are compiled for (`osrep_lr-linux-x86_64.o`, ...-win32.o) for
linux-x86_64, linux-x86, linux-arm64, win64 and win32. For another target
compile `src/c/*.c` with `-O3 -fno-builtin -fno-stack-protector` (they call
nothing from libc) and put them, with their plain names (`osrep_lr.o`), on
the object path. `obj/<target>/` still has each target's objects under
their plain names, as before.
With `-dOSREP_NO_NATIVE` the units are all Pascal and need no object: the
streams are byte for byte the same, slower.

Memory: `OsrepM6EncMem` and `OsrepM6DecMem` (besides the input and output
buffers). Threads: `TOsrepM6Params.Threads` (default 1: only the calling
thread; 0: one per CPU, up to 8) speeds up `OsrepM6Encode`; the stream is
the same for any value. On Unix the program needs `cthreads` first in its
uses clause; without it the search stays on the calling thread. Decoding
uses one thread. In a static Linux executable the threads of Free Pascal
crash: compile with `-dOSREP_NO_THREADS`, and everything stays on the calling
thread.

Progress and cancellation: `OsrepSetHooks` and `OsrepClearHooks`, in
`osrep_format.pas`.

## The command line in the program: `osrep_cli.pas`

`OsrepRunArgs(Args, InH, OutH, ErrH, CloseHandles)` runs one `osrep`
command line (without the program name) in the calling process: "-" is
`InH`/`OutH` (POSIX descriptors, Windows HANDLEs; -1 = the process's own),
the messages go to `ErrH`, and it returns the CLI's exit code (0, 2 command
line, 3 I/O or memory, 4 damaged data) without ending the process. The
bytes are the `osrep` program's with the same arguments. `osrep_run` is the
same with C arguments (libsrep's `srep_run` form, UTF-8 strings); it closes
the handles it was given. Each call keeps its state to itself, frees what
it allocated and stops the threads it started (`-m6 -tN`), so calls may run
at the same time; on Unix the program uses `cthreads` first, and ignores
SIGPIPE if it writes to pipes. It uses the same objects plus
`osrep_cdc.o` (`-dup`, `-m1`, `-m2`).

License: MIT (`LICENSE`).
