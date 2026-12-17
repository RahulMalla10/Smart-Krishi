import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:krishi_smart/core/images/image_reference.dart';
import 'package:krishi_smart/core/l10n/locale_provider.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/providers/app_providers.dart';
import 'package:krishi_smart/features/disease_detection/data/disease_repository.dart';

class DiseaseDetectionScreen extends ConsumerStatefulWidget {
  const DiseaseDetectionScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<DiseaseDetectionScreen> createState() =>
      _DiseaseDetectionScreenState();
}

class _DiseaseDetectionScreenState extends ConsumerState<DiseaseDetectionScreen> {
  DiseaseResult? _lastResult;
  bool _loading = false;
  String? _error;

  Future<void> _scan({required bool fromCamera}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(diseaseRepositoryProvider);
      final result = fromCamera
          ? await repo.scanFromCamera()
          : await repo.scanFromGallery();
      if (!mounted) return;
      setState(() => _lastResult = result);
    } on OperationCancelledException {
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Identify a plant disease',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            'Take or choose a clear photo of a leaf. The model identifies the plant and checks for common diseases.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _loading ? null : () => _scan(fromCamera: true),
            icon: const Icon(Icons.camera_alt),
            label: const Text('Take a photo'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : () => _scan(fromCamera: false),
            icon: const Icon(Icons.photo_library),
            label: const Text('Choose from gallery'),
          ),
          if (_loading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Analyzing photo on the server…'),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              children: [
                if (_lastResult != null) ...[
                  _ResultCard(result: _lastResult!),
                  const SizedBox(height: 16),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                  child: Text(
                    strings.t('Recent scans', 'हालका स्क्यानहरू'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const _ScanHistory(),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Disease Detection')),
      body: content,
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final DiseaseResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image(
                image: imageProviderForPath(result.imagePath) ??
                    const AssetImage('assets/logo/logo.png'),
                height: 160,
                width: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  height: 96,
                  color: theme.colorScheme.surfaceContainerHighest,
                  alignment: Alignment.center,
                  child: const Icon(Icons.image_not_supported_outlined),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(result.plantName, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(result.diseaseLabel, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Chip(
                avatar: Icon(
                  result.confidence >= 0.6
                      ? Icons.verified_outlined
                      : Icons.help_outline,
                  size: 18,
                ),
                label: Text(
                  'Model confidence: ${(result.confidence * 100).toStringAsFixed(1)}%',
                ),
              ),
            ),
            if (result.confidence < 0.6) ...[
              const SizedBox(height: 8),
              _InformationSection(
                icon: Icons.warning_amber_outlined,
                title: 'Result needs confirmation',
                content:
                    'Do not use this result to choose a treatment. Try a clear, well-lit close-up and ask a local agriculture expert to check the symptoms.',
                color: theme.colorScheme.errorContainer,
              ),
            ],
            const SizedBox(height: 12),
            if (result.confidence >= 0.6) ...[
              _InformationSection(
                icon: Icons.info_outline,
                title: 'About this condition',
                content: result.description,
              ),
              const SizedBox(height: 10),
              _InformationSection(
                icon: Icons.tips_and_updates_outlined,
                title: 'Recommended next steps',
                content: result.remedy,
                color: theme.colorScheme.primaryContainer,
              ),
            ] else
              _InformationSection(
                icon: Icons.lock_outline,
                title: 'Treatment guidance hidden',
                content:
                    'Disease information and treatment are hidden because this prediction is not confident enough.',
              ),
            const SizedBox(height: 8),
            Text(
              'This AI result is a screening aid, not a confirmed diagnosis. Follow local agricultural extension advice; use crop treatments only when locally approved and exactly as labeled.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _InformationSection extends StatelessWidget {
  const _InformationSection({
    required this.icon,
    required this.title,
    required this.content,
    this.color,
  });

  final IconData icon;
  final String title;
  final String content;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color ?? theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: theme.textTheme.titleSmall),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(content, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _ScanHistory extends ConsumerWidget {
  const _ScanHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder(
      future: ref.read(diseaseRepositoryProvider).history(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Could not load scan history: ${snapshot.error}',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snapshot.data!;
        if (items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('No scans yet')),
          );
        }
        return ListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: items.map((row) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.history),
                ),
                title: Text(row['disease_label'] as String? ?? ''),
                subtitle: Text(
                  '${row['crop_id'] ?? ''} · '
                  '${(((row['confidence'] as num?) ?? 0) * 100).toStringAsFixed(0)}% · '
                  '${row['scanned_at'] ?? ''}',
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
