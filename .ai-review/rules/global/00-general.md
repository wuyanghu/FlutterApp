# 通用缺陷

## 空安全与类型

- 强制解包 `!`、`as` 强转、`late` 变量在赋值前使用：判断是否可能为 null 或类型不符。
- 可空值直接调方法；`List.first` / `last` / `[i]` 未判空或未判越界。
- `Map` 取值后用 `!` 断言存在，但上游可能没写入。

## 异常与资源

- `async` 调用未 `await`、未 `catch`，导致未处理异常或顺序错乱。
- 文件、Socket、`StreamSubscription`、`Timer`、`AnimationController`、`TextEditingController`、`FocusNode`、`ScrollController` 创建后没有对应释放。
- `try/catch` 吞掉异常后静默继续，或只打印却当作成功。

## 数据与安全

- 日志、异常信息、埋点里打印 token、密码、手机号、身份证、密钥。
- 敏感数据明文落盘；API Key / secret 硬编码在代码或资源里。
- 拼接 URL / SQL 时未校验外部输入；文件路径直接使用用户输入。

## 明显逻辑错误

- 条件取反、边界差一、循环变量用错、复制粘贴残留（常量 / 文案 / 类名对不上）。
- 浮点数用 `==` 比较；金额用 `double` 累加。
- `DateTime` 未处理时区；本地时间与 UTC 混用。
