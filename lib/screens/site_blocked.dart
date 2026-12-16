import 'package:flutter/material.dart';

import '../site_guard.dart';
import '../theme.dart';

/// 域名不在白名单时的拦截页。
///
/// 只做一件事：明确告诉访问者「这个域名没有开放」，并给出当前域名与申诉路径，
/// 不泄露站点内容，也不把内部错误暴露出来。
class SiteBlockedScreen extends StatefulWidget {
  const SiteBlockedScreen({super.key});

  @override
  State<SiteBlockedScreen> createState() => _SiteBlockedScreenState();
}

class _SiteBlockedScreenState extends State<SiteBlockedScreen> {
  bool _checking = false;

  Future<void> _retry() async {
    setState(() => _checking = true);
    await SiteGuard.instance.load();
    if (!mounted) return;
    setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final host = SiteGuard.currentHost;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    gradient: kBrandGradient,
                    borderRadius: BorderRadius.circular(kRadiusMd + 4),
                    boxShadow: [
                      BoxShadow(
                        color: kBrand.withValues(alpha: 0.28),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.favorite_rounded,
                      color: Colors.white, size: 32),
                ),
                const SizedBox(height: kSpace5),
                const Text(
                  '本站暂未开放访问',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: kFontXl,
                    fontWeight: FontWeight.bold,
                    color: kText,
                  ),
                ),
                const SizedBox(height: kSpace2),
                const Text(
                  '生活笔记目前只在授权站点内开放访问。\n如果你需要接入，请联系运营方添加域名。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: kFontSm,
                    color: kSub,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: kSpace5),
                if (host.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: kSpace4, vertical: kSpace3),
                    decoration: BoxDecoration(
                      color: kField,
                      borderRadius: BorderRadius.circular(kRadiusMd),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          '当前访问域名',
                          style: TextStyle(fontSize: kFontXs, color: kSub),
                        ),
                        const SizedBox(height: kSpace1),
                        Text(
                          host,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: kFontBody,
                            fontWeight: FontWeight.w600,
                            color: kText,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: kSpace5),
                QPrimaryButton(
                  _checking ? '正在检查…' : '重新检查',
                  height: 46,
                  loading: _checking,
                  onTap: _checking ? null : _retry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
