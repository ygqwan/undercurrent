# 参与贡献

欢迎通过 [Issues](https://github.com/ygqwan/undercurrent/issues) 报告问题或提出建议。请提供应用版本、macOS 版本、Mac 芯片、显示器型号，以及操作步骤和预期结果。

提交代码前运行：

```sh
zsh scripts/test.sh
python3 scripts/test-release.py
python3 scripts/version.py check
zsh scripts/build.sh
```

涉及黑屏测试时，先确认恢复快捷键可用，并保存正在使用的应用状态。核心测试使用替身，不会黑屏或退出个人应用。

较大变更请先通过 Issue 讨论。Pull Request 应说明具体问题、变化后的行为和验证结果；版本标签由维护者在发布时创建。

提交到本项目的贡献按 GPL-3.0-or-later 提供，不要求额外的 CLA。
