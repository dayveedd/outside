import 'package:flutter/material.dart';
import '../../core/services/hybrid_ai_service.dart';
import '../../core/theme/app_theme.dart';

class HybridSourceBadge extends StatelessWidget {
  final HybridAIResult result;
  final bool compact;

  const HybridSourceBadge({
    super.key,
    required this.result,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLocal = result.isOnDevice;
    final bgColor = isLocal ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF);
    final borderColor =
        isLocal ? const Color(0xFFA7F3D0) : const Color(0xFFBFDBFE);
    final fgColor = isLocal ? const Color(0xFF047857) : AppColors.primary;

    final latencyLabel = result.latencyMs > 0 ? ' • ${result.latencyMs}ms' : '';
    final label = compact
        ? (isLocal ? 'On-Device$latencyLabel' : 'Cloud$latencyLabel')
        : '${isLocal ? 'On-Device' : 'Cloud'} • ${result.engine}$latencyLabel';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isLocal ? Icons.bolt_rounded : Icons.cloud_done_outlined,
            size: 14,
            color: fgColor,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                color: fgColor,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
