import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../models/scan_models.dart';
import '../services/api_service.dart';
import '../theme/trustlens_theme.dart';
import '../widgets/dashed_cream_card.dart';
import '../widgets/honey_button.dart';
import '../widgets/mascot_avatar.dart';
import '../widgets/verdict_card.dart';
import 'result_screen.dart';

class ScanScreen extends StatefulWidget {
  final TrustLensApiService api;
  final bool isWide;
  final VoidCallback onScanCompleted;

  const ScanScreen({
    super.key,
    required this.api,
    required this.isWide,
    required this.onScanCompleted,
  });

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  ScanModality _modality = ScanModality.sms;
  final _textCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();

  Uint8List? _pickedBytes;
  String? _pickedFilename;
  bool _includeEla = true;
  bool _loading = false;
  ScanResult? _result;
  String? _error;

  @override
  void dispose() {
    _textCtrl.dispose();
    _subjectCtrl.dispose();
    super.dispose();
  }

  Future<void> _pasteAndScan() async {
    if (_modality == ScanModality.sms || _modality == ScanModality.email) {
      if (_textCtrl.text.trim().isEmpty) {
        final clip = await Clipboard.getData(Clipboard.kTextPlain);
        if (clip?.text != null && clip!.text!.trim().isNotEmpty) {
          setState(() => _textCtrl.text = clip.text!.trim());
        }
      }
    }
    await _runScan();
  }

  Future<void> _pickImage() async {
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() {
      _pickedBytes = bytes;
      _pickedFilename = f.name;
      _error = null;
    });
  }

  Future<void> _runSample(QuickSample sample) async {
    setState(() {
      _modality = sample.modality;
      _subjectCtrl.text = sample.subject;
      _textCtrl.text = sample.text;
      _error = null;
    });
    await _runScan();
  }

  Future<void> _runScan() async {
    if (!_modality.isLive) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_modality.label} scanning is coming soon once its dataset is trained!',
          ),
        ),
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      ScanResult res;
      if (_modality == ScanModality.sms) {
        final txt = _textCtrl.text.trim();
        if (txt.isEmpty) {
          throw Exception('Paste or type a message first!');
        }
        res = await widget.api.scanSms(txt);
      } else if (_modality == ScanModality.email) {
        final body = _textCtrl.text.trim();
        if (body.isEmpty) {
          throw Exception('Paste the email body first!');
        }
        res = await widget.api.scanEmail(
          subject: _subjectCtrl.text.trim(),
          body: body,
        );
      } else {
        if (_pickedBytes == null) {
          await _pickImage();
          if (_pickedBytes == null) {
            setState(() => _loading = false);
            return;
          }
        }
        res = await widget.api.scanImage(
          bytes: _pickedBytes!,
          filename: _pickedFilename ?? 'uploaded_image.jpg',
          includeEla: _includeEla,
        );
      }

      if (!mounted) return;
      setState(() => _result = res);
      widget.onScanCompleted();

      if (!widget.isWide) {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ResultScreen(result: res)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _reset() {
    setState(() {
      _result = null;
      _error = null;
      _textCtrl.clear();
      _subjectCtrl.clear();
      _pickedBytes = null;
      _pickedFilename = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: widget.isWide ? 36 : 18,
        vertical: widget.isWide ? 24 : 16,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: widget.isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: _buildLeftPanel(context)),
                    const SizedBox(width: 28),
                    Expanded(flex: 10, child: _buildRightPanel(context)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildLeftPanel(context),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildLeftPanel(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Greeting + Mascot peeking
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.isWide ? 'Welcome greeting:' : 'Hey there!',
                    style: GoogleFonts.nunito(
                      fontSize: 13.5,
                      color: TrustLensColors.textLavender,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.isWide
                        ? "Got a bad feeling\nabout a message?\nLet's check it!"
                        : "Got a fishy message?\nDrop it under the lens!",
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                          fontSize: widget.isWide ? 34 : 26,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            MascotAvatar(
              mood: MascotMood.detective,
              size: widget.isWide ? 118 : 88,
            ),
          ],
        ),

        const SizedBox(height: 18),

        // Warm Cream Dashed Dropzone Card
        DashedCreamCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_modality == ScanModality.sms) _buildSmsInput(),
              if (_modality == ScanModality.email) _buildEmailInput(),
              if (_modality == ScanModality.image) _buildImageInput(),
              if (_modality == ScanModality.audio ||
                  _modality == ScanModality.video)
                _buildComingSoonInput(),
              const SizedBox(height: 14),
              HoneyButton(
                label: _modality == ScanModality.image
                    ? (_pickedBytes == null
                        ? 'Choose Photo & Scan!'
                        : 'Analyze Image!')
                    : _modality.isLive
                        ? (widget.isWide ? 'Paste & Scan It!' : 'Scan Now')
                        : 'Coming Soon',
                icon: _modality.isLive
                    ? Icons.auto_awesome_rounded
                    : Icons.hourglass_bottom_rounded,
                loading: _loading,
                onPressed: _modality == ScanModality.sms ||
                        _modality == ScanModality.email
                    ? _pasteAndScan
                    : _runScan,
              ),
            ],
          ),
        ),

        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: TrustLensColors.danger.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: TrustLensColors.danger.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: TrustLensColors.danger,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: GoogleFonts.nunito(
                      color: TrustLensColors.textLight,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 20),

        // 5-Modality Picker Row (SMS, Email, Image, Audio, Video)
        Text(
          'Choose Content Type',
          style: GoogleFonts.fredoka(
            fontSize: 15,
            color: TrustLensColors.textLavender,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final m in ScanModality.values) ...[
              Expanded(child: _modalityTile(m)),
              if (m != ScanModality.values.last) const SizedBox(width: 8),
            ],
          ],
        ),

        const SizedBox(height: 20),

        // Quick-Sample tags (great for instant demos!)
        Text(
          'Quick-Sample tags',
          style: GoogleFonts.fredoka(
            fontSize: 15,
            color: TrustLensColors.textLavender,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final sample in kQuickSamples)
              ActionChip(
                onPressed: _loading ? null : () => _runSample(sample),
                backgroundColor: TrustLensColors.cardSurfaceLight,
                side: BorderSide(
                  color: TrustLensColors.cardBorder.withValues(alpha: 0.5),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                label: Text(
                  '${sample.emoji} ${sample.label}',
                  style: GoogleFonts.nunito(
                    color: TrustLensColors.textLight,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildSmsInput() {
    return Column(
      children: [
        TextField(
          controller: _textCtrl,
          minLines: 4,
          maxLines: 6,
          style: GoogleFonts.nunito(
            color: TrustLensColors.inkDark,
            fontWeight: FontWeight.w700,
            fontSize: 14.5,
          ),
          decoration: InputDecoration(
            hintText: 'Drop or paste any suspicious SMS, WhatsApp, or chat message…',
            hintStyle: GoogleFonts.nunito(
              color: TrustLensColors.inkMuted.withValues(alpha: 0.75),
              fontWeight: FontWeight.w600,
            ),
            border: InputBorder.none,
          ),
        ),
      ],
    );
  }

  Widget _buildEmailInput() {
    return Column(
      children: [
        TextField(
          controller: _subjectCtrl,
          style: GoogleFonts.nunito(
            color: TrustLensColors.inkDark,
            fontWeight: FontWeight.w800,
            fontSize: 14.5,
          ),
          decoration: InputDecoration(
            hintText: 'Email subject…',
            hintStyle: GoogleFonts.nunito(
              color: TrustLensColors.inkMuted.withValues(alpha: 0.75),
            ),
            border: UnderlineInputBorder(
              borderSide: BorderSide(
                color: TrustLensColors.creamBorder.withValues(alpha: 0.8),
              ),
            ),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(
                color: TrustLensColors.creamBorder.withValues(alpha: 0.8),
              ),
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: TrustLensColors.inkDark, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _textCtrl,
          minLines: 4,
          maxLines: 6,
          style: GoogleFonts.nunito(
            color: TrustLensColors.inkDark,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
          decoration: InputDecoration(
            hintText: 'Paste the email body here…',
            hintStyle: GoogleFonts.nunito(
              color: TrustLensColors.inkMuted.withValues(alpha: 0.75),
            ),
            border: InputBorder.none,
          ),
        ),
      ],
    );
  }

  Widget _buildImageInput() {
    return InkWell(
      onTap: _pickImage,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            if (_pickedBytes != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 165),
                  child: Image.memory(_pickedBytes!, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _pickedFilename ?? 'Selected image',
                style: GoogleFonts.nunito(
                  color: TrustLensColors.inkDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ] else ...[
              const Icon(
                Icons.image_search_rounded,
                size: 52,
                color: TrustLensColors.inkMuted,
              ),
              const SizedBox(height: 8),
              Text(
                'Tap to pick a photo or screenshot',
                style: GoogleFonts.fredoka(
                  color: TrustLensColors.inkDark,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'JPG, PNG, TIF, or BMP • max 15 MB',
                style: GoogleFonts.nunito(
                  color: TrustLensColors.inkMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Checkbox(
                  value: _includeEla,
                  activeColor: TrustLensColors.inkDark,
                  onChanged: (v) => setState(() => _includeEla = v ?? true),
                ),
                Text(
                  'Generate ELA tampering heatmap',
                  style: GoogleFonts.nunito(
                    color: TrustLensColors.inkDark,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComingSoonInput() {
    final isAudio = _modality == ScanModality.audio;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        children: [
          Icon(
            isAudio ? Icons.mic_rounded : Icons.videocam_rounded,
            size: 52,
            color: TrustLensColors.inkMuted,
          ),
          const SizedBox(height: 8),
          Text(
            '${_modality.label} Detection — Coming Soon!',
            textAlign: TextAlign.center,
            style: GoogleFonts.fredoka(
              color: TrustLensColors.inkDark,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isAudio
                ? 'AI voice-clone & scam-call audio analysis plugs right in here once the audio dataset is added.'
                : 'Deepfake video frame + audio track analysis plugs right in here once the video dataset is added.',
            textAlign: TextAlign.center,
            style: GoogleFonts.nunito(
              color: TrustLensColors.inkMuted,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _modalityTile(ScanModality m) {
    final active = _modality == m;
    final IconData icon;
    switch (m) {
      case ScanModality.sms:
        icon = Icons.sms_rounded;
      case ScanModality.email:
        icon = Icons.email_rounded;
      case ScanModality.image:
        icon = Icons.image_rounded;
      case ScanModality.audio:
        icon = Icons.mic_rounded;
      case ScanModality.video:
        icon = Icons.videocam_rounded;
    }

    return GestureDetector(
      onTap: () => setState(() {
        _modality = m;
        _error = null;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
          color: active
              ? TrustLensColors.honeyGold
              : TrustLensColors.cardSurfaceLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: active
                ? TrustLensColors.honeyGold
                : TrustLensColors.cardBorder.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: active
                      ? TrustLensColors.inkDark
                      : TrustLensColors.textLight,
                ),
                if (!m.isLive)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: TrustLensColors.comingSoon,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              m.label,
              style: GoogleFonts.nunito(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: active
                    ? TrustLensColors.inkDark
                    : TrustLensColors.textLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightPanel(BuildContext context) {
    if (_result != null) {
      return VerdictCard(result: _result!, onScanAnother: _reset);
    }

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: TrustLensColors.cardSurface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: TrustLensColors.cardBorder.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          MascotAvatar(
            mood: _loading ? MascotMood.detective : MascotMood.safe,
            size: 132,
            showBorder: true,
          ),
          const SizedBox(height: 18),
          Text(
            _loading ? 'Investigating under the lens…' : 'Ready to inspect!',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 24),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _loading
                ? 'Checking language patterns, suspicious links, and editing clues.'
                : 'Paste a message, email, or drop a photo on the left — or tap a Quick-Sample tag below to see TrustLens in action!',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 14.5),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: const [
              _MiniStatusPill('SMS • Live', true),
              _MiniStatusPill('Email • Live', true),
              _MiniStatusPill('Image • Live', true),
              _MiniStatusPill('Audio • Soon', false),
              _MiniStatusPill('Video • Soon', false),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _MiniStatusPill extends StatelessWidget {
  final String text;
  final bool live;

  const _MiniStatusPill(this.text, this.live);

  @override
  Widget build(BuildContext context) {
    final c = live ? TrustLensColors.safe : TrustLensColors.comingSoon;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: GoogleFonts.nunito(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: c,
        ),
      ),
    );
  }
}
