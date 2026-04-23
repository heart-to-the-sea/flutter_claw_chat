import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:proj/chat/openclaw_chat_client.dart';

class QrPairingPage extends StatefulWidget {
  const QrPairingPage({super.key});

  @override
  State<QrPairingPage> createState() => _QrPairingPageState();
}

class _QrPairingPageState extends State<QrPairingPage> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final TextEditingController _manualPayloadController = TextEditingController();
  bool _isClaiming = false;

  Future<void> _claimWithPayload(String payload) async {
    if (_isClaiming) {
      return;
    }
    setState(() {
      _isClaiming = true;
    });

    try {
      final PairingResult result =
          await OpenClawChatClient.claimWithQrPayload(payload);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('配对失败：$error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isClaiming = false;
        });
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final ClipboardData? data = await Clipboard.getData('text/plain');
    final String text = data?.text?.trim() ?? '';
    if (text.isNotEmpty) {
      _manualPayloadController.text = text;
    }
  }

  @override
  void dispose() {
    _scannerController.dispose();
    _manualPayloadController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('扫码配对'),
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: MobileScanner(
              controller: _scannerController,
              onDetect: (BarcodeCapture capture) {
                if (_isClaiming) {
                  return;
                }
                String payload = '';
                for (final Barcode barcode in capture.barcodes) {
                  final String value = barcode.rawValue?.trim() ?? '';
                  if (value.isNotEmpty) {
                    payload = value;
                    break;
                  }
                }
                if (payload.isEmpty) {
                  return;
                }
                _claimWithPayload(payload);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: <Widget>[
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('无法扫码时可粘贴配对串：'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _manualPayloadController,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'openclaw-chat://pair?...',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: _isClaiming ? null : _pasteFromClipboard,
                      child: const Text('粘贴'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isClaiming
                          ? null
                          : () => _claimWithPayload(
                                _manualPayloadController.text.trim(),
                              ),
                      child: _isClaiming
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('配对'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
