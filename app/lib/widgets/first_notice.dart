import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../telemetry.dart' show kTelemetryEndpoint;
import '../theme/k_colors.dart';

Future<void> showFirstNotice(BuildContext context) {
  final k = context.k;
  const hasTelemetry = kTelemetryEndpoint != '';
  Widget item(IconData icon, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: k.deep),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: k.text)),
                  const SizedBox(height: 3),
                  Text(body,
                      style: TextStyle(
                          fontSize: 13.5, height: 1.5, color: k.t2)),
                ],
              ),
            ),
          ],
        ),
      );
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('first-notice'),
      backgroundColor: k.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(kIsWeb ? '使用须知（网页版）' : '使用须知',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            item(
                Icons.auto_awesome_outlined,
                '近十万词库，随时可自定义',
                '收录近十万条词汇与词组搭配，并配有原创语法与写作专题。中文释义与例句经多轮语言模型辅助整理与校对，'
                    '如遇可商榷之处请以印尼语原文为准；每张词卡与语法页均可点击铅笔自由编辑，'
                    '${kIsWeb ? '修改保存在当前浏览器本地。' : '修改只存本机。'}'),
            item(
                Icons.volume_up_outlined,
                '词典参考与语音说明',
                '音标参考印尼语大词典（KBBI），本版不含 KBBI 释义，点「看 KBBI」可直达官网核对；'
                    '单词与短语发音采用印尼语神经网络语音合成，个别词的重音或读法请以实际语境为准。'
                    '${kIsWeb ? '首次进入请轻触一次页面解锁浏览器自动发音；学习后网页版会在后台按词频静默缓存离线语音包（约 220 MB，分 512 片存入浏览器沙盒），使用流量时可点右下角悬浮进度球暂停，或在「设置 → 离线语音包」清理。' : '全库语音已内置离线随包，无须联网即可秒播。'}'),
            if (kIsWeb)
              item(
                  Icons.web_outlined,
                  '学习记录与离线语音只存在当前浏览器中',
                  '本网页版没有账号和云同步，词库、进度、笔记与离线语音均集中保存在你自己的浏览器私有沙盒中（不会在手机「文件」里产生散文件），他人无法看到。'
                      '首次缓存完语音后，即使断网或开启飞行模式也能正常背词、看语法与听发音。'
                      '清理浏览器缓存、切换浏览器或长期未打开时数据可能丢失，建议在「设置 → 记忆算法」定期导出学习数据包备份；'
                      'iPhone Safari 推荐点分享 →「添加到主屏幕」以获得更稳定的全屏体验。')
            else
              item(
                  Icons.phone_android_outlined,
                  '学习记录只存在这台手机上',
                  '没有账号和云同步，卸载或清除应用数据会清空本地进度。'
                      '换机或重装前，请在「设置 → 记忆算法」导出学习数据包备份。'),
            if (kIsWeb)
              item(
                  Icons.lock_outline,
                  '数据本地处理，AI 接口按需直连',
                  '背词、查词、语法与统计均在浏览器本地运行，网页版不含拍照抓词功能${hasTelemetry ? '。' : '，也不会向作者上传任何数据。'}'
                      '只有你在「设置 → AI 助手」填入自己的 API Key 并发起提问时，才会由浏览器直接请求对应服务商（部分服务商可能受浏览器跨域限制，请勿在公共设备上保存 Key）。')
            else
              item(
                  Icons.wifi_off_outlined,
                  '连接大模型之前离线运行',
                  '背词、查词、语法、统计都在本机完成，App 自身不主动发出网络请求。'
                      '点参考链接（KBBI 官网、印尼语榜单等）会打开系统浏览器访问第三方页面。'
                      '只有你在「设置 → AI 助手」填入自己的 API Key 并提问时，'
                      '才会把提问和当前话题的资料发给你选的服务商；不内置 Key、不经中转${hasTelemetry ? '。' : '、不收集使用数据。'}'
                      '若使用支持同 Key 联网的服务商（如 DeepSeek、智谱 GLM）或在设置里启用了搜索服务，'
                      '仅在本地词库与知识库均无答案时按需将搜索词发往对应服务商查网页作参考（可在设置中随时关闭）。'
                      '例外：拍照抓词用的 Google ML Kit 会按 Google 说明发送诊断信息，图片和文字仅在手机本地识别、不上传。'),
            if (hasTelemetry)
              item(
                  Icons.favorite_border_rounded,
                  '给作者点亮一颗「有人在背词」的小灯（可随时关闭）',
                  'KataMemo 是由印尼语学习者利用课余时间维护的工具。你的词库、笔记、进度与 API Key 始终只保存在本机，绝不上传。'
                      '唯一会轻轻发出的，只是每天最多一条「今天有位匿名同学打开了软件 / 完成了背词」的计数信号'
                      '（靠本机随机生成的匿名编号去重，不记 IP、不采账号、不看你背了什么词）——只为让我们知道真的有人在用，也有底气继续打磨词库。'
                      '如果你偏好彻底零联网，随时可在「设置 → 匿名学习计数」一键关闭，所有功能不受任何影响。'),
            item(Icons.school_outlined, '仅供学习参考',
                '本应用帮助你高效背词与梳理语法，不能替代权威词典或正式课程。'),
          ],
        ),
      ),
      actions: [
        FilledButton(
          key: const ValueKey('first-notice-ok'),
          style: FilledButton.styleFrom(
              backgroundColor: k.brand, foregroundColor: k.onbrand),
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('我知道了'),
        ),
      ],
    ),
  );
}
