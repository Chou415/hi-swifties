/// 付费功能总开关（客户端）
///
/// 审核期间置为 false：会员中心入口不显示，App 表现与未接支付时完全一致；
/// 会员页、确认支付页和服务端接口代码都保留，审核通过后改回 true 重新打包即可恢复。
const bool kPayFeatureEnabled = false;
