#!/bin/sh
# 测试用的假 hc：模拟 events 订阅和 get。
case "$1" in
  events)
    if [ -n "$FAKE_HC_EXIT" ]; then
      echo x >> "$FAKE_HC_COUNT"
      exit 1
    fi
    echo '{"channel":null,"seq":1,"terminals":[{"address":"t1","state":"live","status":{"state":"working","app":"claude-code"},"status_ms":1000,"turn":0,"labels":{"herdr.space":"sp1"},"title":"orig"}]}'
    echo '{"jsonrpc":"2.0","method":"event","params":{"type":"status","terminal":"t1","seq":2,"data":{}}}'
    exec sleep 30
    ;;
  get)
    echo '{"address":"t1","state":"live","status":{"state":"working","app":"claude-code"},"status_ms":1000,"turn":0,"labels":{"herdr.space":"sp1"},"title":"refetched"}'
    ;;
esac
