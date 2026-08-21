import 'package:flutter/material.dart';

import 'app_controller.dart';
import 'config.dart';
import 'models.dart';

const _seed = Color(0xFF176B5B);

class DialectAssistantApp extends StatelessWidget {
  const DialectAssistantApp({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '方言助手',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _seed),
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFFF7F9F6),
      cardTheme: const CardThemeData(elevation: 0, margin: EdgeInsets.zero),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    ),
    home: AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        if (!controller.initialized) return const SplashScreen();
        if (!controller.activated) return InviteScreen(controller: controller);
        return HomeShell(controller: controller);
      },
    ),
  );
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, required this.controller});
  final AppController controller;
  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  final _code = TextEditingController();
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.record_voice_over_rounded,
                  size: 76,
                  color: _seed,
                ),
                const SizedBox(height: 22),
                Text(
                  '方言助手',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '光山方言转普通话 · 亲友内测版',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 34),
                TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: '一次性邀请码',
                    prefixIcon: Icon(Icons.key_outlined),
                  ),
                  onSubmitted: (_) => widget.controller.activate(_code.text),
                ),
                if (widget.controller.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    widget.controller.errorMessage!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: widget.controller.activating
                      ? null
                      : () => widget.controller.activate(_code.text),
                  icon: widget.controller.activating
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 13),
                    child: Text('进入内测'),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  '首次激活不需要手机号。设备令牌仅用于控制内测资格和费用，普通录音不会保存在我们的服务器。',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});
  final AppController controller;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  @override
  Widget build(BuildContext context) {
    final pages = [
      RecorderPage(controller: widget.controller),
      HistoryPage(controller: widget.controller),
      SettingsPage(controller: widget.controller),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('方言助手'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Chip(
              avatar: Icon(
                widget.controller.providerMode == 'mock'
                    ? Icons.science_outlined
                    : Icons.cloud_done_outlined,
                size: 18,
              ),
              label: Text(
                widget.controller.providerMode == 'mock' ? '模拟服务' : '讯飞服务',
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.mic_none),
            selectedIcon: Icon(Icons.mic),
            label: '翻译',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: '历史'),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: '设置',
          ),
        ],
      ),
    );
  }
}

class RecorderPage extends StatelessWidget {
  const RecorderPage({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
    children: [
      if (controller.phase == AppPhase.result && controller.current != null)
        ResultPanel(controller: controller, record: controller.current!)
      else ...[
        Text(
          '把光山话说给我听',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        const Text('点击开始，完整说完一句话后停止。最长30秒。', textAlign: TextAlign.center),
        const SizedBox(height: 42),
        if (controller.phase == AppPhase.processing) ...[
          const Center(
            child: SizedBox.square(
              dimension: 62,
              child: CircularProgressIndicator(strokeWidth: 6),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            controller.processingMessage,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ] else ...[
          Center(
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: controller.phase == AppPhase.recording
                  ? controller.stopRecording
                  : controller.startRecording,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: controller.phase == AppPhase.recording
                      ? Colors.red.shade600
                      : _seed,
                  boxShadow: [
                    BoxShadow(
                      color:
                          (controller.phase == AppPhase.recording
                                  ? Colors.red
                                  : _seed)
                              .withValues(alpha: .22),
                      blurRadius: 26,
                      spreadRadius: 8,
                    ),
                  ],
                ),
                child: Icon(
                  controller.phase == AppPhase.recording
                      ? Icons.stop_rounded
                      : Icons.mic_rounded,
                  color: Colors.white,
                  size: 72,
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            controller.phase == AppPhase.recording
                ? _formatDuration(controller.elapsedMilliseconds)
                : '点击开始录音',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (controller.phase == AppPhase.recording) ...[
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: controller.cancelRecording,
              icon: const Icon(Icons.close),
              label: const Text('取消本次录音'),
            ),
          ],
        ],
        if (controller.errorMessage != null) ...[
          const SizedBox(height: 30),
          ErrorCard(message: controller.errorMessage!),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: controller.retryPendingAudio,
            icon: const Icon(Icons.refresh),
            label: const Text('重新处理'),
          ),
        ],
        const SizedBox(height: 46),
        const PrivacyHint(),
      ],
    ],
  );

  static String _formatDuration(int milliseconds) {
    final seconds = milliseconds ~/ 1000;
    final tenths = (milliseconds % 1000) ~/ 100;
    return '00:${seconds.toString().padLeft(2, '0')}.$tenths';
  }
}

class ResultPanel extends StatefulWidget {
  const ResultPanel({
    super.key,
    required this.controller,
    required this.record,
  });
  final AppController controller;
  final TranslationRecord record;
  @override
  State<ResultPanel> createState() => _ResultPanelState();
}

class _ResultPanelState extends State<ResultPanel> {
  late final TextEditingController _text = TextEditingController(
    text: widget.record.mandarinText,
  );
  bool _consent = false;
  @override
  void didUpdateWidget(covariant ResultPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.mandarinText != widget.record.mandarinText) {
      _text.text = widget.record.mandarinText;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              onPressed: widget.controller.resetResult,
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 12),
            Text(
              '普通话结果',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _text,
                  minLines: 3,
                  maxLines: 8,
                  style: Theme.of(context).textTheme.titleLarge,
                  decoration: const InputDecoration(
                    labelText: '可直接修改不准确的文字',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: widget.controller.playSpeech,
                      icon: const Icon(Icons.volume_up),
                      label: const Text('播放普通话'),
                    ),
                    OutlinedButton.icon(
                      onPressed: widget.controller.playOriginal,
                      icon: const Icon(Icons.graphic_eq),
                      label: const Text('回放原录音'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          widget.controller.updateTextAndSpeech(_text.text),
                      icon: const Icon(Icons.refresh),
                      label: const Text('保存并重新合成'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (widget.controller.errorMessage != null) ...[
          const SizedBox(height: 14),
          ErrorCard(message: widget.controller.errorMessage!),
        ],
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: record.contributionId != null
                ? Row(
                    children: [
                      const Icon(Icons.volunteer_activism, color: _seed),
                      const SizedBox(width: 12),
                      const Expanded(child: Text('已自愿贡献这条语料')),
                      TextButton(
                        onPressed: () =>
                            widget.controller.deleteContribution(record),
                        child: const Text('撤回'),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _consent,
                        onChanged: (value) =>
                            setState(() => _consent = value ?? false),
                        title: const Text('自愿贡献本次原录音和修正结果'),
                        subtitle: const Text('默认不贡献，保存180天，可随时撤回。'),
                        controlAffinity: ListTileControlAffinity.leading,
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.tonalIcon(
                          onPressed: !_consent || widget.controller.contributing
                              ? null
                              : widget.controller.contributeCurrent,
                          icon: const Icon(Icons.volunteer_activism),
                          label: Text(
                            widget.controller.contributing ? '正在贡献…' : '确认贡献',
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: widget.controller.resetResult,
          icon: const Icon(Icons.mic),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('继续翻译'),
          ),
        ),
      ],
    );
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.controller});
  final AppController controller;
  @override
  Widget build(BuildContext context) {
    if (controller.history.isEmpty) {
      return const Center(child: Text('还没有本地历史记录'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: controller.history.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final record = controller.history[index];
        return Card(
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            title: Text(
              record.mandarinText,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${record.createdAt.month}月${record.createdAt.day}日 ${record.createdAt.hour.toString().padLeft(2, '0')}:${record.createdAt.minute.toString().padLeft(2, '0')}',
            ),
            leading: IconButton.filledTonal(
              onPressed: () => controller.playSpeech(record),
              icon: const Icon(Icons.play_arrow),
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'original') controller.playOriginal(record);
                if (value == 'delete') controller.deleteHistoryItem(record);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'original', child: Text('回放原录音')),
                PopupMenuItem(value: 'delete', child: Text('删除记录')),
              ],
            ),
          ),
        );
      },
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller});
  final AppController controller;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Card(
        child: Column(
          children: [
            const ListTile(
              leading: Icon(Icons.shield_outlined),
              title: Text('隐私与数据'),
              subtitle: Text('普通录音直接发送讯飞识别，不在我们的服务器保存。普通话整理与合成也由讯飞云服务处理。'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('清空本地历史'),
              subtitle: Text('当前 ${controller.history.length} 条'),
              onTap: controller.history.isEmpty
                  ? null
                  : controller.clearHistory,
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('匿名设备编号'),
              subtitle: SelectableText(controller.deviceId ?? '未知'),
            ),
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('版本'),
              subtitle: Text('${AppConfig.appVersion} 内测版'),
            ),
            ListTile(
              leading: const Icon(Icons.link_off),
              title: const Text('退出内测激活'),
              subtitle: const Text('不会删除本地历史记录'),
              onTap: controller.deactivate,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      const PrivacyHint(),
    ],
  );
}

class PrivacyHint extends StatelessWidget {
  const PrivacyHint({super.key});
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(
      context,
    ).colorScheme.secondaryContainer.withValues(alpha: .5),
    child: const Padding(
      padding: EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline),
          SizedBox(width: 12),
          Expanded(child: Text('默认只在本机保留历史。只有你主动勾选并确认贡献时，原录音和修正结果才会上传。')),
        ],
      ),
    ),
  );
}

class ErrorCard extends StatelessWidget {
  const ErrorCard({super.key, required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.errorContainer,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}
