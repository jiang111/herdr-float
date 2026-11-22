#!/bin/sh
# 测试用的假 hc：模拟 events 订阅和 get。
# FAKE_HC_EXIT=1   events 启动就退出（记一次到 FAKE_HC_COUNT）
# FAKE_HC_STALL=1  events 发完快照后不再输出任何东西，也不发心跳（记一次到 FAKE_HC_COUNT）
# FAKE_HC_SLOWGET=1 get 要 0.6 秒才返回；events 在 0.3 秒后发 removed
# FAKE_HC_QUICKREMOVE=1 status 事件后立刻发 removed（落在 100ms 合并窗口里）
T1='{"address":"t1","state":"live","status":{"state":"working","app":"claude-code"},"status_ms":1000,"turn":0,"labels":{"herdr.space":"sp1"},"title":"orig"}'
case "$1" in
  events)
    if [ -n "$FAKE_HC_EXIT" ]; then
      echo x >> "$FAKE_HC_COUNT"
      exit 1
    fi
    echo '{"channel":null,"seq":1,"terminals":['"$T1"']}'
    if [ -n "$FAKE_HC_STALL" ]; then
      echo x >> "$FAKE_HC_COUNT"
      exec sleep 30
    fi
    echo '{"jsonrpc":"2.0","method":"event","params":{"type":"status","terminal":"t1","seq":2,"data":{}}}'
    if [ -n "$FAKE_HC_QUICKREMOVE" ]; then
      echo '{"jsonrpc":"2.0","method":"event","params":{"type":"removed","terminal":"t1","seq":3,"data":{}}}'
    fi
    if [ -n "$FAKE_HC_SLOWGET" ]; then
      sleep 0.3
      echo '{"jsonrpc":"2.0","method":"event","params":{"type":"removed","terminal":"t1","seq":3,"data":{}}}'
    fi
    exec sleep 30
    ;;
  get)
    [ -n "$FAKE_HC_SLOWGET" ] && sleep 0.6
    echo '{"address":"t1","state":"live","status":{"state":"working","app":"claude-code"},"status_ms":1000,"turn":0,"labels":{"herdr.space":"sp1"},"title":"refetched"}'
    ;;
esac
