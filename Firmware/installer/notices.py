"""Emit notices for the reviewed Nearby images. Run from the repo root in an IDF shell."""
from hashlib import sha256
from pathlib import Path
import os
import re
import shutil
import sys

compiler = shutil.which("riscv32-esp-elf-gcc")
if not compiler or not os.getenv("IDF_PATH"):
    sys.exit("Activate ESP-IDF 6.1.1 with the ESP32-C6 toolchain first.")
idf = Path(os.environ["IDF_PATH"])
components = idf / "components"
licenses = Path(compiler).resolve().parents[1] / "share/licenses"
nimble = components / "bt/host/nimble/nimble"
sections = []


def read(file):
    return file.read_text(encoding="utf-8").strip()


def header(file, marker="Copyright (c)"):
    """Extract the original notice from a C comment, omitting the comment delimiters."""
    text = read(components / file)
    start = text.index(marker)
    block = text[start:text.index("*/", start)]
    return re.sub(r"^ ?\* ?", "", block, flags=re.M).strip()


def line_header(file, stop):
    block = read(components / file).split(stop, 1)[0]
    return re.sub(r"^// ?", "", block, flags=re.M).strip()


def section(name, *parts):
    sections.append(name + "\n" + "=" * len(name) + "\n\n" + "\n\n".join(parts))


apache = read(idf / "LICENSE")
for radio in ["esp_phy", "esp_coex"]:
    if read(components / radio / "lib/LICENSE") != apache:
        sys.exit(f"Review {radio} licensing before staging these images.")

section("Nearby firmware for XIAO ESP32-C6", read(Path("LICENSE")))
section("ESP-IDF 6.1.1 and radio libraries",
        "Copyright (C) 2015-2026 Espressif Systems (Shanghai) CO LTD",
        read(components / "esp_phy/lib/README.rst"),
        read(components / "esp_coex/lib/README.md"), apache)
controller = components / "bt/controller/lib_esp32c6/esp32c6-bt-lib"
section("ESP32-C6 Bluetooth controller",
        "Copyright 2017-2026 Espressif Systems (Shanghai) CO., LTD.",
        "https://github.com/espressif/esp32c6-bt-lib/blob/ea17af797777f4bd32e8b77692c9c838ea89e298/README.md#license",
        read(controller / "README.md"), read(controller / "NOTICE"))
bundles = read(nimble / "LICENSE")
section("NimBLE host", read(nimble / "NOTICE"),
        "Security manager adaptation under Apache 2.0. Copyright (c) 2015 Intel Corporation.",
        "Original package credits follow. These include files for other targets.",
        bundles[bundles.index("This product bundles queue.h"):],
        header("bt/host/nimble/nimble/porting/nimble/include/os/queue.h"),
        header("bt/host/nimble/nimble/porting/nimble/src/os_mbuf.c"))
section("TinyCrypt and micro-ecc", read(components / "bt/common/tinycrypt/LICENSE"))
section("Mbed TLS and TF-PSA-Crypto",
        "Copyright The Mbed TLS Contributors. Copyright (C) 2006-2015, ARM Limited, All Rights Reserved.",
        "The Apache 2.0 alternative applies here. See the license above.")
section("FreeRTOS kernel",
        "Copyright (C) 2021 Amazon.com, Inc. or its affiliates. All Rights Reserved.",
        read(components / "freertos/FreeRTOS-Kernel/LICENSE.md"))
section("TLSF allocator headers", """Copyright (c) 2006-2016, 2024 Matthew Conte
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
   this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright notice,
   this list of conditions and the following disclaimer in the documentation
   and/or other materials provided with the distribution.
3. Neither the name of the copyright holder nor the names of its contributors
   may be used to endorse or promote products derived from this software
   without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.""")
section("lwIP headers", "Copyright (c) 2001-2004 Swedish Institute of Computer Science.",
        read(components / "lwip/lwip/COPYING"),
        header("lwip/lwip/src/include/lwip/ip6_addr.h"), header("lwip/lwip/src/include/lwip/ip6_zone.h"))
section("RISC-V headers", header("riscv/include/riscv/encoding.h"),
        line_header("riscv/include/riscv/csr.h", "#pragma once"))
section("UBSan support", line_header("esp_system/ubsan.c", "#include"))
section("ESP-IDF C library adaptations",
        header("esp_libc/platform_include/endian.h", "SPDX-FileCopyrightText:"),
        header("esp_libc/src/port/riscv/memcpy.c"),
        read(components / "esp_libc/COPYING.NEWLIB").split("(2) University of California")[0].strip())
section("GCC C++ runtime and headers",
        "Copyright Free Software Foundation, Inc. and The GNU Toolchain Authors.",
        read(licenses / "gcc/COPYING.RUNTIME"), read(licenses / "gcc/COPYING3"))
section("C++ header credits",
        "Boost-derived shared pointer code. Copyright (C) 1998, 1999 Greg Colvin and Beman Dawes.\n"
        "Copyright (C) 2001, 2002, 2003 Peter Dimov and Multi Media Ltd.",
        read(licenses / "gcc/libphobos/src/LICENSE_1_0.txt"),
        read(licenses / "gcc/libstdc++-v3/include/pstl/LICENSE.txt"))
section("Picolibc runtime and headers",
        "The compiler supplies this full component inventory. Only a subset is linked into the image.",
        read(licenses / "picolibc/COPYING.picolibc"))

data = ("\n\n\n".join(sections) + "\n").encode("utf-8")
digest = sha256(data).hexdigest()
if digest != "eb1702d42bd12029b215860849bad4f410ea12a6edc2e94d1406f2365f351620":
    sys.exit(f"Firmware notices changed ({digest}). Review the SDK, toolchain and notices before distribution.")
sys.stdout.buffer.write(data)
