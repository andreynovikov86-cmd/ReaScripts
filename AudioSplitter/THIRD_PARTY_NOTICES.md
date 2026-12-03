[English guide](README.md) · [Руководство на русском](README_RU.md)

# Third-party notices

The Lua download contains Audio Splitter code and the notices for the components it incorporates. It contains no trained checkpoints or example recordings. The installer retrieves the runtime, ReaImGui when needed, and the pinned KJ inference sources from their upstream projects. Models are downloaded separately when selected.

| Component | Source |
| --- | --- |
| MDX23C model architecture | Adapted from [Music Source Separation Training by ZFTurbo](https://github.com/ZFTurbo/Music-Source-Separation-Training/tree/f0b527736e7da24eae5b561a2bb1efd0569ec757). MIT. |
| Smule Renaissance Small inference architecture | Adapted from [Smule Renaissance Small](https://huggingface.co/smulelabs/Smule-Renaissance-Small). MIT. |
| LOUDAR restoration | Adapted from [LOUDAR](https://github.com/michalsvento/loudar/tree/9f3bd1659991b584afcfa7a3ac395c0512f24237), MIT, and [Linear Consistency Autoencoders 0.1.4](https://pypi.org/project/linear-cae/0.1.4/), Apache 2.0. The corresponding licenses and notices are in the script bundle. |
| ReaImGui and Lua loader | [ReaImGui upstream release](https://github.com/cfillion/reaimgui/releases/tag/v0.10.0.5) and [loader source](https://github.com/cfillion/reaimgui/blob/v0.10.0.5/shims/imgui.lua). The installer downloads these files from upstream. See the [ReaImGui license notices](https://github.com/cfillion/reaimgui#license). |
| KJ vocal inference | [Kimberley Jensen’s inference sources](https://github.com/KimberleyJensen/Mel-Band-Roformer-Vocal-Model/tree/25f44ffb55ee3c301281bba21b2d6d311cb69ae2), incorporating ideas and code from [BS-RoFormer](https://github.com/lucidrains/BS-RoFormer) and Music Source Separation Training. At installation, Audio Splitter applies a fixed mel filter and a Metal-compatible scatter operation to the pinned source. |
| Python and Apple Silicon acceleration | [Python Build Standalone](https://github.com/astral-sh/python-build-standalone), [PyTorch](https://pytorch.org/), [MLX](https://github.com/ml-explore/mlx) and [MLX Audio Separator](https://github.com/ssmall256/mlx-audio-separator) are retrieved as runtime dependencies. |

Model terms vary. A public download or a published test score does not establish a license for every use. Open the model’s source from the catalog and check the original terms for your intended use.

## Included MIT notices

### Music Source Separation Training

```text
MIT License

Copyright (c) 2024 Roman Solovyev (ZFTurbo)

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

### Smule Renaissance Small

```text
MIT License

Copyright (c) 2025 smulelabs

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
