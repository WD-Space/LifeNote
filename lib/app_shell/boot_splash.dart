part of '../app_shell.dart';

/// 启动加载态：品牌化占位，替代裸转圈。
class QBootSplash extends StatelessWidget {
  const QBootSplash({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                gradient: kBrandGradient,
                borderRadius: BorderRadius.circular(kRadiusLg),
                boxShadow: [
                  BoxShadow(
                    color: kBrand.withValues(alpha: 0.28),
                    blurRadius: 22,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.favorite_rounded,
                color: Colors.white,
                size: 36,
              ),
            ),
            const SizedBox(height: kSpace5),
            const Text(
              '生活笔记',
              style: TextStyle(
                fontSize: kFontXl,
                fontWeight: FontWeight.bold,
                color: kText,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: kSpace2),
            const Text(
              '本机空间 · 家庭空间 · 内容由你掌控',
              style: TextStyle(fontSize: kFontSm, color: kSub),
            ),
            const SizedBox(height: kSpace8),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: kBrand),
            ),
          ],
        ),
      ),
    );
  }
}
