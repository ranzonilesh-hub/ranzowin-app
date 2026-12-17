import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../app_version.dart';

class AdminAppUpdateScreen extends StatefulWidget {
  const AdminAppUpdateScreen({super.key});

  @override
  State<AdminAppUpdateScreen> createState() => _AdminAppUpdateScreenState();
}

class _AdminAppUpdateScreenState extends State<AdminAppUpdateScreen> {
  final _versionCtrl = TextEditingController(text: kAppVersion);
  final _buildCtrl = TextEditingController(text: '$kAppBuildNumber');
  final _minBuildCtrl = TextEditingController(text: '0');
  final _titleCtrl = TextEditingController(text: 'New App Update Available!');
  final _messageCtrl = TextEditingController(
    text:
        'RANZOWIN ka naya version aa gaya hai. Behtar speed aur naye features ke liye abhi update karein.',
  );
  final _urlCtrl = TextEditingController(text: kDefaultDownloadUrl);

  final _ref = FirebaseFirestore.instance.collection('config').doc('app_update');
  bool _forceUpdate = false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _versionCtrl.dispose();
    _buildCtrl.dispose();
    _minBuildCtrl.dispose();
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  void _showMsg(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _load() async {
    try {
      final doc = await _ref.get();
      final d = doc.data();
      if (d != null) {
        final v = (d['latestVersion'] ?? '').toString().trim();
        final b = (d['latestBuild'] as num?)?.toInt();
        final mb = (d['minSupportedBuild'] as num?)?.toInt();
        final t = (d['title'] ?? '').toString().trim();
        final m = (d['message'] ?? '').toString().trim();
        final u = (d['downloadUrl'] ?? '').toString().trim();
        if (v.isNotEmpty) _versionCtrl.text = v;
        if (b != null) _buildCtrl.text = '$b';
        if (mb != null) _minBuildCtrl.text = '$mb';
        if (t.isNotEmpty) _titleCtrl.text = t;
        if (m.isNotEmpty) _messageCtrl.text = m;
        if (u.isNotEmpty) _urlCtrl.text = u;
        _forceUpdate = d['forceUpdate'] == true;
      }
    } catch (e) {
      _showMsg('Load failed: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final version = _versionCtrl.text.trim();
    final build = int.tryParse(_buildCtrl.text.trim());
    final minBuild = int.tryParse(_minBuildCtrl.text.trim()) ?? 0;
    final title = _titleCtrl.text.trim();
    final message = _messageCtrl.text.trim();
    final url = _urlCtrl.text.trim();

    if (version.isEmpty) {
      _showMsg('Version likho (jaise 1.0.16)');
      return;
    }
    if (build == null || build < 1) {
      _showMsg('Build number 1 ya usse bada number hona chahiye');
      return;
    }
    if (!url.startsWith('https://') && !url.startsWith('http://')) {
      _showMsg('Valid download URL daalo (https://...)');
      return;
    }

    setState(() => _saving = true);
    try {
      await _ref.set({
        'latestVersion': version,
        'latestBuild': build,
        'minSupportedBuild': minBuild < 0 ? 0 : minBuild,
        'title': title.isEmpty ? 'New App Update Available!' : title,
        'message': message.isEmpty
            ? 'RANZOWIN ka naya version aa gaya hai. Abhi update karein.'
            : message,
        'downloadUrl': url,
        'forceUpdate': _forceUpdate,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      _showMsg('App update notification live ho gaya!');
    } catch (e) {
      _showMsg('Save error: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'App Update Alert',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.red,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0x1FF59E0B),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber),
                    ),
                    child: Text(
                      'Current Admin APK: v$kAppVersion (Build $kAppBuildNumber)\n'
                      'Jab naya APK release karo, Build number badha kar Save dabao — sabhi installed apps mein update popup & banner dikh jayega.',
                      style: const TextStyle(fontSize: 12.5, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _versionCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Latest Version',
                            hintText: '1.0.16',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _buildCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Latest Build #',
                            hintText: '3',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _minBuildCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Min Supported Build (optional)',
                      helperText:
                          'Isse kam build wale users ko force update dikhega (0 = off)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notification Title',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _messageCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Update Message',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Download URL',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Force Update'),
                    subtitle: const Text(
                      'On karne par purane version ke users bina update kiye app use nahi kar payenge.',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _forceUpdate,
                    activeThumbColor: Colors.red,
                    onChanged: (v) => setState(() => _forceUpdate = v),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _saving ? null : _save,
                      icon: const Icon(Icons.system_update),
                      label: _saving
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              'PUBLISH UPDATE ALERT',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
