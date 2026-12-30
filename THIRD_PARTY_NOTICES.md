# Third-Party Notices

TinyASR Studio is licensed under the Apache License 2.0 (see `LICENSE`). It uses the third-party components below.

## TinyASR, TinyLID and TinyPar

- Source: <https://github.com/dkaraush/tinyasr>, statically linked at the commit pinned in `scripts/build-tinyasr.sh`
- Models: <https://huggingface.co/TelegramMessenger/TinyASR>, downloaded at runtime
- License: Apache License 2.0, the same text as `LICENSE`

The models were trained primarily on [YODAS v3](https://huggingface.co/datasets/espnet/yodas3) by ESPnet, licensed under [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). See the dataset card for per-source attribution.

## Rust standard library

- Source: <https://github.com/rust-lang/rust>, statically linked as part of TinyASR
- License: MIT OR Apache-2.0, used here under the Apache License 2.0

## Silero VAD

- Source: <https://github.com/snakers4/silero-vad>, model downloaded at runtime
- License: MIT

```text
MIT License

Copyright (c) 2020-present Silero Team

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
