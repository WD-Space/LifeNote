import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_auth.dart';
import '../models.dart';
import '../theme.dart';

/// 登录页：邮箱验证码（渐进显隐）/ 微信 / WorkBuddy 账号 三种方式。
/// 交互：先填邮箱 → 点「获取验证码」→ 验证码框带 60s 倒计时滑出 → 填码点「登录 / 注册」。
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool agreed = false;
  final _accountCtl = TextEditingController();
  final _codeCtl = TextEditingController();
  bool sending = false;
  bool submitting = false;
  int countdown = 0;
  Timer? _timer;

  /// 已发送待校验的验证码（send 与 verify 分离，verify 不重发）。
  String? _pendingRecipient;
  String? _pendingVerificationId;
  bool _pendingExisting = false;
  String? _error;

  /// 验证码步骤是否已展开（渐进显隐）。
  bool _showCode = false;

  bool get _emailValid =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_accountCtl.text.trim());

  @override
  void dispose() {
    _timer?.cancel();
    _accountCtl.dispose();
    _codeCtl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!agreed) {
      setState(() => _error = '请先勾选用户协议与隐私政策');
      return;
    }
    final account = _accountCtl.text.trim();
    if (!_emailValid) {
      setState(() => _error = '请输入正确的邮箱地址');
      return;
    }
    if (!appState.cloudReady) {
      setState(() => _error = '云服务未连接，暂时无法发送验证码，请刷新页面重试');
      return;
    }
    setState(() {
      sending = true;
      _error = null;
    });
    final res = await CloudAuth.sendOtp(email: account);
    final err = res['error'];
    if (err is Map) {
      setState(() {
        sending = false;
        _error = (err['message'] ?? '验证码发送失败，请稍后重试').toString();
      });
      return;
    }
    final data = res['data'];
    if (data is! Map) {
      setState(() {
        sending = false;
        _error = '验证码发送失败，请稍后重试';
      });
      return;
    }
    _pendingRecipient = account;
    _pendingVerificationId = data['verificationId']?.toString();
    _pendingExisting = data['isExistingUser'] == true;
    setState(() {
      sending = false;
      _showCode = true;
      countdown = 60;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => countdown = countdown > 0 ? countdown - 1 : 0);
      if (countdown == 0) t.cancel();
    });
    appState.showToast(_pendingExisting ? '验证码已发送，欢迎回来' : '验证码已发送');
  }

  Future<void> _submit() async {
    if (!agreed) {
      setState(() => _error = '请先勾选用户协议与隐私政策');
      return;
    }
    final account = _accountCtl.text.trim();
    if (_pendingRecipient != account || _pendingVerificationId == null) {
      setState(() => _error = '请先获取当前账号的验证码');
      return;
    }
    final token = _codeCtl.text.trim();
    if (token.isEmpty) {
      setState(() => _error = '请输入验证码');
      return;
    }
    setState(() {
      submitting = true;
      _error = null;
    });
    final res = await CloudAuth.verifyOtp(
      email: account,
      verificationId: _pendingVerificationId!,
      isExistingUser: _pendingExisting,
      token: token,
    );
    final err = res['error'];
    if (err is Map) {
      setState(() {
        submitting = false;
        _error = (err['message'] ?? '验证码校验失败').toString();
      });
      return;
    }
    final data = res['data'];
    final user = data is Map ? data['user'] : null;
    var name = user is Map ? (user['name'] ?? '').toString() : '';
    // 新注册用户没有昵称：用邮箱前缀做默认名，
    // 否则评论、发布里的 owner_name 会是空（显示成「用户」）。
    if (name.isEmpty) {
      name = account.split('@').first;
    }
    appState.cloudSignedIn(name: name, account: account, provider: 'email');
  }

  Future<void> _oauth(String provider) async {
    if (!agreed) {
      setState(() => _error = '请先勾选用户协议与隐私政策');
      return;
    }
    if (!appState.cloudReady) {
      setState(() => _error = '云服务未连接，登录暂不可用，请刷新页面重试');
      return;
    }
    setState(() => _error = null);
    final res = await CloudAuth.signInWithOAuth(provider);
    final err = res['error'];
    if (err is Map) {
      setState(() => _error = (err['message'] ?? '登录失败，请稍后重试').toString());
    } else if (res['data'] is! Map) {
      setState(() => _error = '登录失败，请稍后重试');
    }
    // 成功时 signInWithOAuth 内部已跳转授权页
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Scaffold(
      backgroundColor: Colors.white,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(30, 40, 30, 24 + bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (appState.canGoBack) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: QPressable(
                    onTap: () => appState.pop(),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: kField,
                        borderRadius: BorderRadius.circular(kRadiusLg),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new,
                        size: 15,
                        color: kText,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: kSpace4),
              ],
              _hero(),
              if (appState.loginHint != null) ...[
                const SizedBox(height: 16),
                _hint(),
              ],
              const SizedBox(height: 32),
              _label('邮箱'),
              const SizedBox(height: 8),
              _emailField(),
              const SizedBox(height: 12),
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 320),
                crossFadeState:
                    _showCode ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                firstChild: const SizedBox.shrink(),
                secondChild: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _label('验证码'),
                    const SizedBox(height: 8),
                    _codeField(),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _errorRow(),
              ],
              const SizedBox(height: 18),
              QPrimaryButton(
                _showCode
                    ? (submitting ? '登录中...' : '登录 / 注册')
                    : (sending ? '发送中...' : '获取验证码'),
                height: 50,
                loading: _showCode ? submitting : sending,
                onTap: _showCode
                    ? (agreed && !submitting ? _submit : null)
                    : (agreed && _emailValid && !sending && countdown == 0
                        ? _sendCode
                        : null),
              ),
              const SizedBox(height: 26),
              _divider('其他登录方式'),
              const SizedBox(height: 16),
              _loginBtn(Icons.chat_bubble_rounded, '微信登录',
                  const Color(0xFF07C160), () => _oauth('wechat')),
              const SizedBox(height: 10),
              _loginBtn(Icons.account_circle_rounded, 'WorkBuddy 账号登录',
                  const Color(0xFF2B5CFF), () => _oauth('workbuddy')),
              const SizedBox(height: 22),
              _agreement(),
              const SizedBox(height: 10),
              _guest(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _hero() => Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              gradient: kBrandGradient,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                    color: kBrand.withValues(alpha: 0.34),
                    blurRadius: 32,
                    offset: const Offset(0, 12))
              ],
            ),
            alignment: Alignment.center,
            child:
                const Icon(Icons.favorite_rounded, color: Colors.white, size: 40),
          ),
          const SizedBox(height: 18),
          const Text('生活笔记',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.bold,
                  color: kText,
                  letterSpacing: 1)),
          const SizedBox(height: 7),
          const Text('找到同频的人，分享真实生活',
              textAlign: TextAlign.center,
              style: TextStyle(color: kSub, fontSize: 13)),
        ],
      );

  Widget _hint() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: kBrandSoft,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline, size: 15, color: kBrand),
            const SizedBox(width: 6),
            Expanded(
              child: Text(appState.loginHint!,
                  style: const TextStyle(fontSize: 12, color: kBrand)),
            ),
          ],
        ),
      );

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: kText)),
      );

  Widget _emailField() => SizedBox(
        height: 50,
        child: TextField(
          controller: _accountCtl,
          keyboardType: TextInputType.emailAddress,
          onChanged: (_) => setState(() => _error = null),
          style: const TextStyle(fontSize: 14, color: kText),
          decoration: InputDecoration(
            counterText: '',
            hintText: '请输入邮箱地址',
            hintStyle: const TextStyle(fontSize: 13.5, color: kPlaceholder),
            prefixIcon:
                const Icon(Icons.mail_outline_rounded, color: kSub, size: 19),
            filled: true,
            fillColor: kInputFill,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kInputRadius),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kInputRadius),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kInputRadius),
              borderSide: const BorderSide(color: kBrand, width: 1.2),
            ),
          ),
        ),
      );

  Widget _codeField() => SizedBox(
        height: 50,
        child: TextField(
          controller: _codeCtl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          onChanged: (_) => setState(() => _error = null),
          style: const TextStyle(fontSize: 14, color: kText, letterSpacing: 2),
          decoration: InputDecoration(
            counterText: '',
            hintText: '请输入验证码',
            hintStyle: const TextStyle(fontSize: 13.5, color: kPlaceholder),
            prefixIcon:
                const Icon(Icons.verified_user_outlined, color: kSub, size: 19),
            filled: true,
            fillColor: kInputFill,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kInputRadius),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kInputRadius),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(kInputRadius),
              borderSide: const BorderSide(color: kBrand, width: 1.2),
            ),
            suffixIcon: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                widthFactor: 1,
                child: countdown > 0
                    ? Text('${countdown}s 后重发',
                        style: const TextStyle(fontSize: 12, color: kSub))
                    : GestureDetector(
                        onTap: sending
                            ? null
                            : () {
                                _codeCtl.clear();
                                _sendCode();
                              },
                        child: const Text('重新发送',
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: kBrand)),
                      ),
              ),
            ),
          ),
        ),
      );

  Widget _errorRow() => Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 14, color: kBrand2),
          const SizedBox(width: 5),
          Expanded(
            child: Text(_error!,
                style: const TextStyle(color: kBrand2, fontSize: 12.5)),
          ),
        ],
      );

  Widget _divider(String text) => Row(
        children: [
          const Expanded(child: Divider(color: kLine)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(text, style: TextStyle(color: kSub, fontSize: 12)),
          ),
          const Expanded(child: Divider(color: kLine)),
        ],
      );

  /// 第三方登录：统一白底细边 + 品牌色图标，页面上只留一个橙色主按钮。
  Widget _loginBtn(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        child: InkWell(
          borderRadius: BorderRadius.circular(25),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: const Color(0xFFE6E6E9)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 8),
                Text(label,
                    style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: kText)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _agreement() => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 18,
            height: 18,
            child: Checkbox(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                side: const BorderSide(color: kSub, width: 1.4),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4)),
                value: agreed,
                activeColor: kBrand,
                onChanged: (v) => setState(() => agreed = v ?? false)),
          ),
          const SizedBox(width: 7),
          const Text('已阅读并同意 ',
              style: TextStyle(color: kSub, fontSize: 12.5)),
          _agreementLink('《用户协议》', 'terms'),
          const Text(' 和 ',
              style: TextStyle(color: kSub, fontSize: 12.5)),
          _agreementLink('《隐私政策》', 'privacy'),
        ],
      );

  Widget _agreementLink(String label, String kind) => GestureDetector(
        onTap: () => appState.push('legal', kind),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(label,
              style: const TextStyle(color: kBrand, fontSize: 12.5)),
        ),
      );

  /// 底部出口：首屏已是游客态，这里给的是「不登录也能继续逛」的退路。
  Widget _guest() => Center(
        child: TextButton(
          onPressed: () => appState.canGoBack ? appState.pop() : null,
          style: TextButton.styleFrom(
            foregroundColor: kSub,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('暂不登录，先逛逛',
                  style: TextStyle(color: kSub, fontSize: 13)),
              const SizedBox(width: 3),
              Icon(Icons.arrow_forward_ios_rounded, size: 11, color: kSub),
            ],
          ),
        ),
      );
}

/// 兴趣图标：用统一线性图标替代 emoji，保证跨平台观感一致。
const Map<String, IconData> _interestIcon = {
  'fa-utensils': Icons.restaurant_rounded,
  'fa-dumbbell': Icons.fitness_center_rounded,
  'fa-camera': Icons.photo_camera_rounded,
  'fa-plane': Icons.flight_takeoff_rounded,
  'fa-tent': Icons.terrain_rounded,
  'fa-mug-saucer': Icons.local_cafe_rounded,
  'fa-paintbrush': Icons.palette_rounded,
  'fa-couch': Icons.weekend_rounded,
  'fa-shirt': Icons.checkroom_rounded,
};

/// 兴趣引导页：品牌化首启体验。
///
/// 气氛渐变背景 + 品牌 hero + 进度点 + 可缩放勾选的兴趣卡 + 错位入场动画。
/// 保留原有 3–5 个限制与 finishOnboarding 数据落库逻辑。
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  List<Interest> interests = [];
  final Set<String> picks = {};

  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void initState() {
    super.initState();
    interests = (jsonDecode(bridge.interests()) as List)
        .map((e) => Interest.fromJson(e))
        .toList();
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  void _toggle(Interest it) {
    HapticFeedback.selectionClick();
    setState(() {
      if (picks.contains(it.id)) {
        picks.remove(it.id);
      } else if (picks.length < 5) {
        picks.add(it.id);
      } else {
        appState.showToast('最多选择 5 个');
      }
    });
  }

  /// 每张卡按 index 错位入场。
  Animation<double> _itemAnim(int i) => CurvedAnimation(
        parent: _enter,
        curve: Interval(
          (0.06 * i).clamp(0.0, 0.45),
          (0.48 + 0.06 * i).clamp(0.0, 1.0),
          curve: Curves.easeOutCubic,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final count = picks.length;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // 顶部柔和品牌光晕，避免纯白底的廉价感
          Positioned(
            top: -140,
            left: -120,
            right: -120,
            height: 420,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      kBrand.withValues(alpha: 0.16),
                      kBrand2.withValues(alpha: 0.04),
                      Colors.white,
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: kSpace6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 跳过：同样写入 onboarded，避免以后每次登录都被追问
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      QPressable(
                        onTap: () =>
                            appState.finishOnboarding(picks.toList()),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: kSpace2, vertical: kSpace2),
                          child: Text(
                            '跳过',
                            style: TextStyle(
                                fontSize: kFontSm,
                                color: kSub,
                                fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                    ],
                  ),
                  _hero(),
                  const SizedBox(height: kSpace8),
                  FadeTransition(
                    opacity: _enter,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '选择你感兴趣的内容',
                          style: TextStyle(
                              fontSize: kFontXl,
                              fontWeight: FontWeight.bold,
                              color: kText),
                        ),
                        const SizedBox(height: kSpace2),
                        const Text(
                          '至少选 3 个，我们会为你推荐同好的笔记与人',
                          style: TextStyle(fontSize: kFontSm, color: kSub),
                        ),
                        const SizedBox(height: kSpace4),
                        _progress(count),
                      ],
                    ),
                  ),
                  const SizedBox(height: kSpace5),
                  Expanded(
                    child: GridView.count(
                      padding: EdgeInsets.zero,
                      crossAxisCount: 3,
                      mainAxisSpacing: kSpace3,
                      crossAxisSpacing: kSpace3,
                      childAspectRatio: 0.92,
                      children: [
                        for (var i = 0; i < interests.length; i++)
                          _interestCard(interests[i], i),
                      ],
                    ),
                  ),
                  const SizedBox(height: kSpace5),
                  QPrimaryButton(
                    count >= 3 ? '进入生活笔记' : '完成（已选 $count/5，至少 3 个）',
                    onTap: count >= 3
                        ? () => appState.finishOnboarding(picks.toList())
                        : null,
                  ),
                  const SizedBox(height: kSpace4),
                  const Text(
                    '之后可以在「我 · 设置」里随时修改',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: kFontXs, color: kSub),
                  ),
                  const SizedBox(height: kSpace2),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero() => FadeTransition(
        opacity: _enter,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.12),
            end: Offset.zero,
          ).animate(CurvedAnimation(
              parent: _enter, curve: Curves.easeOutCubic)),
          child: Column(
            children: [
              const SizedBox(height: kSpace2),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: kBrandGradient,
                  borderRadius: BorderRadius.circular(kRadiusMd + 4),
                  boxShadow: [
                    BoxShadow(
                      color: kBrand.withValues(alpha: 0.30),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(Icons.favorite_rounded,
                    color: Colors.white, size: 30),
              ),
              const SizedBox(height: kSpace4),
              const Text(
                '欢迎来到生活笔记',
                style: TextStyle(
                  fontSize: kFontDisplay,
                  fontWeight: FontWeight.bold,
                  color: kText,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: kSpace2),
              const Text(
                '找到同频的人，分享真实生活',
                style: TextStyle(fontSize: kFontSm, color: kSub),
              ),
            ],
          ),
        ),
      );

  Widget _progress(int count) => Row(
        children: [
          for (var i = 0; i < 5; i++)
            AnimatedContainer(
              duration: kDurFast,
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.only(right: kSpace2),
              width: i < count ? 18 : 8,
              height: 6,
              decoration: BoxDecoration(
                gradient: i < count ? kBrandGradient : null,
                color: i < count ? null : kLine,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          const Spacer(),
          Text(
            '已选 $count/5',
            style: TextStyle(
              fontSize: kFontXs,
              color: count >= 3 ? kBrand : kSub,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );

  Widget _interestCard(Interest it, int index) {
    final on = picks.contains(it.id);
    final anim = _itemAnim(index);
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.16),
          end: Offset.zero,
        ).animate(anim),
        child: QPressable(
          onTap: () => _toggle(it),
          child: AnimatedScale(
            scale: on ? 1.04 : 1.0,
            duration: kDurFast,
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: kDurFast,
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color: on ? kBrandSoft : Colors.white,
                borderRadius: BorderRadius.circular(kRadiusMd),
                border: Border.all(
                  color: on ? kBrand : kLine,
                  width: on ? 1.5 : 1,
                ),
                boxShadow: on
                    ? [
                        BoxShadow(
                          color: kBrand.withValues(alpha: 0.14),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : kCardShadow,
              ),
              child: Stack(
                children: [
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: kDurFast,
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: on ? kBrandGradient : null,
                            color: on ? null : kField,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            _interestIcon[it.icon] ?? Icons.auto_awesome_rounded,
                            size: 22,
                            color: on ? Colors.white : kSub,
                          ),
                        ),
                        const SizedBox(height: kSpace3),
                        Text(
                          it.name,
                          style: TextStyle(
                            fontSize: kFontSm,
                            color: on ? kBrand : kText,
                            fontWeight:
                                on ? FontWeight.bold : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (on)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: AnimatedScale(
                        scale: on ? 1 : 0,
                        duration: kDurFast,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: const BoxDecoration(
                            gradient: kBrandGradient,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.check_rounded,
                              color: Colors.white, size: 12),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
