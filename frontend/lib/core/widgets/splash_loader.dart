import 'package:flutter/material.dart';

/// Lightweight splash loader that works without a bundled animation asset.
class SplashLoader extends StatelessWidget {
  const SplashLoader({super.key, this.size = 120});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: _FallbackLoader(size: size * 0.5),
    );
  }
}

class _FallbackLoader extends StatefulWidget {
  const _FallbackLoader({required this.size});

  final double size;

  @override
  State<_FallbackLoader> createState() => _FallbackLoaderState();
}

class _FallbackLoaderState extends State<_FallbackLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;

    return RotationTransition(
      turns: _controller,
      child: Icon(Icons.eco, size: widget.size, color: color),
    );
  }
}
