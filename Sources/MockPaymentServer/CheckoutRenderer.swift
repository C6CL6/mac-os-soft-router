import Foundation
import LicenseCore

enum CheckoutRenderer {
    static func render(_ order: PaymentOrderStatusResponse) -> String {
        let machineSuffix = String(order.machineCode.suffix(4))
        let statusText = escape(order.message)
        let actions: String
        if order.status == .pending {
            actions = """
            <form method="post" action="/checkout/\(escape(order.orderID))/success"><button class="primary" type="submit">模拟付款成功</button></form>
            <form method="post" action="/checkout/\(escape(order.orderID))/failure"><button type="submit">模拟付款失败</button></form>
            <form method="post" action="/checkout/\(escape(order.orderID))/cancel"><button class="danger" type="submit">取消订单</button></form>
            """
        } else {
            actions = "<p class=\"done\">可以返回 Mac OS软路由，App 将自动读取结果。</p>"
        }
        return """
        <!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>Mac OS软路由 - 测试收银台</title>
        <style>
        *{box-sizing:border-box}body{margin:0;background:#f4f3ef;color:#241c18;font:16px -apple-system,BlinkMacSystemFont,"PingFang SC",sans-serif;letter-spacing:0}
        main{width:min(620px,calc(100% - 32px));margin:48px auto;background:#fff;border:1px solid #d7d1c8;border-radius:8px;overflow:hidden}
        header{padding:22px 26px;background:#2b1a13;color:#fff;border-bottom:3px solid #bd8b32}h1{font-size:23px;margin:0 0 5px}header p{margin:0;color:#eadfce}
        section{padding:24px 26px}.row{display:flex;justify-content:space-between;gap:16px;padding:12px 0;border-bottom:1px solid #ece8e2}.price{font-size:26px;font-weight:700;color:#9f321f}.status{margin:20px 0;padding:12px;background:#f0f4ef;border-left:4px solid #456b56}
        .actions{display:flex;flex-wrap:wrap;gap:10px}.actions form{margin:0}button{min-height:40px;border:1px solid #b9b2a8;border-radius:6px;background:#fff;padding:0 16px;font-weight:600;cursor:pointer}.primary{background:#9f321f;color:#fff;border-color:#9f321f}.danger{color:#94301f}.done{color:#456b56;font-weight:600}
        footer{padding:14px 26px;background:#f6f3ee;color:#6e665e;font-size:13px}@media(max-width:520px){main{margin:18px auto}.row{align-items:flex-start;flex-direction:column}.actions{display:grid}.actions form,.actions button{width:100%}}
        </style></head><body><main><header><h1>A Mac OS软路由</h1><p>本地测试收银台，不会发生真实扣款</p></header><section>
        <div class="row"><span>套餐</span><strong>\(escape(order.plan.localizedName))</strong></div>
        <div class="row"><span>测试金额</span><strong class="price">\(escape(order.plan.priceText))</strong></div>
        <div class="row"><span>机器码尾号</span><strong>\(escape(machineSuffix))</strong></div>
        <div class="row"><span>订单号</span><code>\(escape(order.orderID))</code></div>
        <div class="status">\(statusText)</div><div class="actions">\(actions)</div>
        </section><footer>仅供本机测试。正式支付环境不会使用这些模拟按钮。</footer></main></body></html>
        """
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}
