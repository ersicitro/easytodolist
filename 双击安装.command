#!/bin/bash
# 双击这个文件即可安装 / 更新「待办」（.sh 双击不会执行，.command 才会）
cd "$(dirname "$0")"
./install.sh
echo ""
echo "按回车关闭这个窗口。"
read -r _
