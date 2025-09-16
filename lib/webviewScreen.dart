import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:file_picker/file_picker.dart';

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  bool _canGoBack = false;

  @override
  void initState() {
    super.initState();

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (url) async {
            bool canBack = await _controller.canGoBack();
            setState(() => _canGoBack = canBack);
          },
        ),
      )
      ..addJavaScriptChannel(
        'Native',
        onMessageReceived: (message) => _handleMessage(message.message),
      )
      ..loadRequest(Uri.parse('https://rfopt-web.vercel.app/'));
  }

  Future<void> _handleMessage(String jsonString) async {
    try {
      final data = jsonDecode(jsonString);
      if (data['type'] == 'SAVE_PDF') {
        final String base64Data = data['data'];
        final String fileName = data['fileName'];

        if (base64Data.isEmpty || fileName.isEmpty) {
          _showAlert('Error', 'Invalid PDF data received');
          return;
        }

        final bytes = base64Decode(base64Data);
        final tempDir = await getTemporaryDirectory();
        final tempPath = '${tempDir.path}/$fileName';
        final tempFile = File(tempPath);
        await tempFile.writeAsBytes(bytes);

        if (Platform.isAndroid) {
          await _saveOnAndroid(tempFile, fileName);
        } else if (Platform.isIOS) {
          await _shareFile(tempFile);
        }
      }
    } catch (e) {
      _showAlert('Error', 'Failed to save PDF file');
      debugPrint('Error handleMessage: $e');
    }
  }

  Future<void> _saveOnAndroid(File file, String fileName) async {
    final status = await Permission.storage.request();
    if (!status.isGranted) {
      _shareFile(file);
      return;
    }

    try {
      String? pickedDir = await FilePicker.platform.getDirectoryPath();
      if (pickedDir != null) {
        final newFile = File('$pickedDir/$fileName');
        await newFile.writeAsBytes(await file.readAsBytes());
        _showAlert('Success', 'PDF saved successfully: $fileName');
      } else {
        await _shareFile(file);
      }
    } catch (e) {
      debugPrint('Android save error: $e');
      await _shareFile(file);
    }
  }

  Future<void> _shareFile(File file) async {
    await Share.shareXFiles([XFile(file.path)], text: 'Save PDF File');
  }

  void _showAlert(String title, String msg) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          )
        ],
      ),
    );
  }

  Future<bool> _onWillPop() async {
    if (_canGoBack) {
      _controller.goBack();
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: SafeArea(
        child: Scaffold(
          body: WebViewWidget(controller: _controller),
        ),
      ),
    );
  }
}