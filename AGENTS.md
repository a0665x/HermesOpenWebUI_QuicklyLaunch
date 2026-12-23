# Hermes QuicklyLaunch 開發入口

先讀 [專案地圖](spec/PROJECT_MAP.md) 和 [交接](spec/STATUS.md)，再選任務所需文件。保留使用者的工作樹修改。

- 以專案根目錄為準，先執行 `python3 spec/scripts/graph.py status`，再查本機 Graphify `graphify-out/graph.json`。缺失或過期時依 [圖譜維護](spec/GRAPHIFY.md) 更新；受限時標明範圍並直接核對原始碼與測試。
- 變更之後批次更新受影響的規格與交接。程式重抽 AST，Markdown 變更須重讀全文及語意，完成後從同一索引重建兩個視圖。不要把 HTML、過去測試或 Git HEAD 當成即時狀態。
- 一般驗證用 `./run.sh test`。不在使用中的 Gateway 上做破壞性測試，不動系統 VPN，不將本機登入、金鑰、記錄或第三方 checkout 納入索引或 Git。
