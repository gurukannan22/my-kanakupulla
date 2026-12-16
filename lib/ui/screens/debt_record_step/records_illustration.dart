part of 'debt_record_step.dart';

class _RecordsIllustration extends StatelessWidget {
  const _RecordsIllustration();

  @override
  Widget build(BuildContext context) {
    Widget card(Color dot, double width) => Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(K.rMd),
        border: Border.all(color: K.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(radius: 12, backgroundColor: dot),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 8, width: 70, color: K.soft),
                const SizedBox(height: 6),
                Container(height: 6, width: 44, color: K.hover),
              ],
            ),
          ),
          Container(height: 8, width: 30, color: K.soft),
        ],
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: 240,
        height: 170,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              top: 0,
              child: Transform.rotate(
                angle: -.06,
                child: card(K.lilac.fg, 200),
              ),
            ),
            Positioned(
              top: 56,
              child: Transform.rotate(angle: .04, child: card(K.peach.fg, 220)),
            ),
            Positioned(top: 112, child: card(K.button, 240)),
          ],
        ),
      ),
    );
  }
}
