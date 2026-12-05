#!/bin/sh
# Системная строка как на маркетинговых скриншотах Apple: 9:41, полная сеть, Wi-Fi, батарея 100 %.
# Работает только для симулятора; на настоящем iPhone строку рисует iOS.
xcrun simctl status_bar booted override \
  --time "9:41" \
  --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 \
  --batteryState discharging --batteryLevel 100
# Сбросить: xcrun simctl status_bar booted clear
