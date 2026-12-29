"""Build the private numeric bridge from verified user inputs, not from an installed game."""

import argparse
import hashlib
import os
import subprocess
import tempfile
from pathlib import Path

import unicorn
from import_game import GAMES, ROOT


def build(output, target, sdk_build, ndk):
    sdk = Path(os.environ.get("UNICORN_SDK", Path(unicorn.__file__).resolve().parent))
    output.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as d:
        tmp = Path(d)
        asm = [
            {
                "macos": ".section __TEXT,__const",
                "windows": '.section .rdata,"dr"',
                "android": ".section .rodata",
            }[target]
        ]
        header = [
            "struct Image {const unsigned char *text,*data,*vars; uint32_t ro,rw,codeSize,constSize,dataSize;};"
        ]
        images = []
        for n, (profile, _, _) in GAMES.items():
            path = ROOT / f".cache/lenen/Le{n:02}/source.bin"
            if not path.is_file():
                images.append("{}")
                continue
            source = path.read_bytes()
            if hashlib.sha256(source).hexdigest() != profile.digest:
                raise ValueError(f"Unexpected build: {path}")
            fields = []
            for index, (_, offset, length) in enumerate(profile.sections):
                symbol = f"le{n}_{index}"
                (tmp / symbol).write_bytes(source[offset : offset + length])
                header.append(f'extern "C" const unsigned char {symbol}[];')
                label = "_" + symbol if target == "macos" else symbol
                asm.extend([f".globl {label}", f"{label}:", f'.incbin "{symbol}"'])
                fields.append(symbol)
            fields += [str(section[0]) for section in profile.sections[1:]]
            fields += [str(section[2]) for section in profile.sections]
            images.append("{" + ",".join(fields) + "}")
        if all(x == "{}" for x in images):
            raise ValueError("Run import_game.py with the local ZIP first")
        header.append("static const Image images[] = {" + ",".join(images) + "};")
        (tmp / "images.h").write_text("\n".join(header) + "\n")
        (tmp / "images.s").write_text("\n".join(asm) + "\n")
        inputs = [
            "-std=c++17",
            "-O2",
            "-Wall",
            "-Wextra",
            "-I.",
            "-I",
            sdk / "include",
            ROOT / "native/lenen/bridge.cpp",
            "images.s",
        ]
        if target == "macos":
            command = [
                "clang++",
                "-dynamiclib",
                *inputs,
                sdk / "lib/libunicorn.a",
                "-Wl,-dead_strip",
                "-Wl,-exported_symbol,_BRLE_*",
            ]
        else:
            if not sdk_build:
                raise ValueError(
                    "Specify --sdk-build pointing at a static Unicorn 2.1.4 x86 build"
                )
            archive = [
                sdk_build.resolve() / name
                for name in (
                    "libunicorn.a",
                    "libx86_64-softmmu.a",
                    "libunicorn-common.a",
                )
            ]
            options = [*inputs, "-Wl,--start-group", *archive, "-Wl,--end-group"]
            if target == "android":
                if not ndk:
                    raise ValueError("Specify --ndk for Android")
                compiler = next(
                    ndk.resolve().glob(
                        "toolchains/llvm/prebuilt/*/bin/aarch64-linux-android28-clang++"
                    )
                )
                command = [
                    compiler,
                    "-shared",
                    "-static-libstdc++",
                    "-fPIC",
                    *options,
                    "-Wl,--exclude-libs,ALL",
                    "-Wl,-z,max-page-size=16384",
                    "-Wl,--no-undefined",
                    "-llog",
                    "-lm",
                    "-ldl",
                    "-s",
                ]
            else:
                command = [
                    "x86_64-w64-mingw32-g++",
                    "-shared",
                    "-static",
                    *options,
                    "-lws2_32",
                    "-s",
                ]
        subprocess.run([*command, "-o", output.name], check=True, cwd=tmp)
        os.replace(tmp / output.name, output)
    print(output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    outputs = {
        "macos": "libbossrush_lenen.dylib",
        "windows": "windows/bossrush_lenen.dll",
        "android": "arm64-v8a/libbossrush_lenen.so",
    }
    parser.add_argument("--target", choices=outputs, default="macos")
    parser.add_argument("--out", type=Path)
    parser.add_argument("--ndk", type=Path)
    parser.add_argument("--sdk-build", type=Path)
    args = parser.parse_args()
    build(
        (args.out or ROOT / ".cache/lenen" / outputs[args.target]).resolve(),
        args.target,
        args.sdk_build,
        args.ndk,
    )
