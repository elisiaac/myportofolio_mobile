import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:myportofolio_mobile/models/experience.dart';
import 'package:myportofolio_mobile/services/api_client.dart';
import 'package:myportofolio_mobile/services/auth_state.dart';
import 'package:myportofolio_mobile/widgets/auth_guard.dart';
import 'package:myportofolio_mobile/widgets/left_drawer.dart';
import 'package:provider/provider.dart';

class ExperienceFormPage extends StatefulWidget {
  const ExperienceFormPage({super.key, this.initialExperience});

  final Experience? initialExperience;

  @override
  State<ExperienceFormPage> createState() => _ExperienceFormPageState();
}

class _ExperienceFormPageState extends State<ExperienceFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _organizationController;
  late final TextEditingController _descriptionController;
  final _picker = ImagePicker();

  static const Map<String, String> _categoryOptions = {
    'internship': 'Internship',
    'research': 'Research',
    'volunteer': 'Volunteer',
    'part-time': 'Part-Time',
    'full-time': 'Full-Time',
    'freelance': 'Freelance',
  };

  late String _category;
  DateTime? _startedAt;
  DateTime? _endedAt;
  late bool _isOngoing;
  Uint8List? _thumbnailBytes;
  String? _thumbnailFilename;
  bool _isSubmitting = false;

  bool get _isEditing => widget.initialExperience != null;

  @override
  void initState() {
    super.initState();
    final exp = widget.initialExperience;
    _titleController = TextEditingController(text: exp?.title ?? '');
    _organizationController = TextEditingController(
      text: exp?.organization ?? '',
    );
    _descriptionController = TextEditingController(
      text: exp?.description ?? '',
    );

    final initCategory = exp?.category ?? 'full-time';
    _category = _categoryOptions.containsKey(initCategory)
        ? initCategory
        : 'full-time';

    _startedAt = exp != null
        ? DateTime.tryParse(exp.startedAt)?.toLocal()
        : null;
    _endedAt = exp?.endedAt != null
        ? DateTime.tryParse(exp!.endedAt!)?.toLocal()
        : null;
    _isOngoing = exp?.isOngoing ?? false;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _organizationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String _formatDateLabel(DateTime? date) {
    if (date == null) return 'Pilih tanggal';
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (isStart ? _startedAt : _endedAt) ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startedAt = picked;
      } else {
        _endedAt = picked;
      }
    });
  }

  Future<void> _pickThumbnail() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      _thumbnailBytes = bytes;
      _thumbnailFilename = picked.name;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_startedAt == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tanggal mulai wajib dipilih!')),
      );
      return;
    }
    if (!_isOngoing && _endedAt != null && _endedAt!.isBefore(_startedAt!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tanggal selesai tidak boleh sebelum tanggal mulai!'),
        ),
      );
      return;
    }

    final loggedIn = await ensureLoggedIn(context);
    if (!loggedIn || !mounted) return;

    final auth = context.read<AuthState>();
    final token = auth.token;
    if (token == null) return;

    setState(() => _isSubmitting = true);
    try {
      final payload = Experience(
        id: widget.initialExperience?.id,
        title: _titleController.text.trim(),
        organization: _organizationController.text.trim(),
        description: _descriptionController.text.trim(),
        category: _category,
        startedAt: _startedAt!.toUtc().toIso8601String(),
        endedAt: _isOngoing ? null : _endedAt?.toUtc().toIso8601String(),
      );

      final apiClient = context.read<ApiClient>();
      if (_isEditing) {
        await apiClient.updateExperience(
          payload,
          token: token,
          thumbnailBytes: _thumbnailBytes,
          thumbnailFilename: _thumbnailFilename,
        );
      } else {
        await apiClient.createExperience(
          payload,
          token: token,
          thumbnailBytes: _thumbnailBytes,
          thumbnailFilename: _thumbnailFilename,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Pengalaman berhasil diperbarui!'
                : 'Pengalaman berhasil ditambahkan!',
          ),
        ),
      );
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 401) {
        await auth.logout();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sesi berakhir. Silakan login kembali.'),
          ),
        );
        await ensureLoggedIn(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan (${e.statusCode}): ${e.message}'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Terjadi kesalahan: $e')));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Center(
          child: Text(
            _isEditing ? 'Edit Experience Form' : 'Add Experience Form',
          ),
        ),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
      ),
      drawer: _isEditing ? null : const LeftDrawer(),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  hintText: 'Contoh: Staff Design & Branding',
                  labelText: 'Posisi / Peran',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(5.0),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Posisi tidak boleh kosong!';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _organizationController,
                decoration: InputDecoration(
                  hintText: 'Contoh: RISTEK Fasilkom UI',
                  labelText: 'Nama Organisasi',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(5.0),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Nama organisasi tidak boleh kosong!';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: InputDecoration(
                  labelText: 'Kategori',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(5.0),
                  ),
                ),
                items: _categoryOptions.entries
                    .map(
                      (e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _category = value);
                  }
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isStart: true),
                      icon: const Icon(Icons.calendar_today, size: 18),
                      label: Text('Mulai: ${_formatDateLabel(_startedAt)}'),
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Masih berlangsung (Ongoing)'),
                value: _isOngoing,
                onChanged: (value) {
                  setState(() {
                    _isOngoing = value ?? false;
                    if (_isOngoing) _endedAt = null;
                  });
                },
              ),
              if (!_isOngoing)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _pickDate(isStart: false),
                        icon: const Icon(Icons.event, size: 18),
                        label: Text('Selesai: ${_formatDateLabel(_endedAt)}'),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickThumbnail,
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text(
                        _thumbnailFilename == null
                            ? (_isEditing
                                  ? 'Ganti Foto Thumbnail (Opsional)'
                                  : 'Pilih Foto Thumbnail (Opsional)')
                            : 'Ganti Foto: $_thumbnailFilename',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_thumbnailBytes != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Hapus foto',
                      onPressed: () {
                        setState(() {
                          _thumbnailBytes = null;
                          _thumbnailFilename = null;
                        });
                      },
                      icon: const Icon(Icons.close, color: Colors.red),
                    ),
                  ],
                ],
              ),
              if (_thumbnailBytes != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    _thumbnailBytes!,
                    width: double.infinity,
                    height: 180,
                    fit: BoxFit.cover,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: 'Jelaskan tanggung jawabmu...',
                  labelText: 'Deskripsi Pengalaman',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(5.0),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Deskripsi tidak boleh kosong!';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              Center(
                child: ElevatedButton(
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.all(Colors.indigo),
                  ),
                  onPressed: _isSubmitting ? null : _submit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24.0,
                      vertical: 12.0,
                    ),
                    child: _isSubmitting
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _isEditing ? 'Update' : 'Save',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
