import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:home_os_mobile/features/documents/document_gateway.dart';
import 'package:home_os_mobile/features/documents/documents_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Screen displaying cached and remote household documents with category filters.
class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(documentsControllerProvider);
      if (!state.isLoading) {
        ref.read(documentsControllerProvider.notifier).refresh();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(documentsControllerProvider);
    final controller = ref.read(documentsControllerProvider.notifier);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final filteredDocuments = state.filteredDocuments;

    return Scaffold(
      key: const Key('documents_screen'),
      appBar: AppBar(
        title: const Text('Documentos'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/'),
        ),
        actions: [
          IconButton(
            key: const Key('documents_refresh_button'),
            tooltip: 'Actualizar',
            onPressed: () => controller.refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('new_document_button'),
        tooltip: 'Subir documento',
        onPressed: () => _showUploadDialog(context),
        child: const Icon(Icons.upload_file_outlined),
      ),
      body: SafeArea(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () => controller.refresh(),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
                  children: [
                    if (state.isOffline) ...[
                      Container(
                        key: const Key('documents_offline_banner'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.cloud_off_outlined,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Modo sin conexión · Mostrando datos guardados',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (state.pendingSyncCount > 0) ...[
                      Container(
                        key: const Key('documents_pending_sync_banner'),
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.sync, size: 16, color: colors.onSurface),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                state.pendingSyncCount == 1
                                    ? '1 cambio pendiente de sincronizar'
                                    : '${state.pendingSyncCount} cambios pendientes de sincronizar',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            key: const Key('documents_stat_total'),
                            label: 'Total',
                            value: '${state.totalCount}',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _StatCard(
                            key: const Key('documents_stat_categories'),
                            label: 'Categorías',
                            value: '${state.categoriesCount}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              key: const Key('documents_filter_ALL'),
                              label: const Text('Todos'),
                              selected: state.selectedCategory == null,
                              onSelected: (_) => controller.selectCategory(null),
                            ),
                          ),
                          for (final category in DocumentCategory.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                key: Key('documents_filter_${category.dbValue}'),
                                label: Text(category.label),
                                selected: state.selectedCategory == category,
                                onSelected: (_) =>
                                    controller.selectCategory(category),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (filteredDocuments.isEmpty)
                      Card(
                        elevation: 0,
                        color: colors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            state.documents.isEmpty
                                ? 'No hay documentos guardados.'
                                : 'No hay documentos en esta categoría.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      )
                    else
                      for (final doc in filteredDocuments) ...[
                        _DocumentCard(
                          key: Key('document_item_${doc.id}'),
                          document: doc,
                          onPreview: () => _showPreviewDialog(context, doc),
                          onDownload: () => _handleDirectDownload(context, doc),
                          onEdit: () => _showEditDialog(context, doc),
                          onDelete: () => _confirmDeleteDocument(context, doc),
                        ),
                        const SizedBox(height: 8),
                      ],
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _showUploadDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _UploadDocumentDialog(
        onSubmit: (input) =>
            ref.read(documentsControllerProvider.notifier).uploadDocument(input),
      ),
    );
  }

  Future<void> _handleDirectDownload(
    BuildContext context,
    DocumentModel doc,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await ref
          .read(documentsControllerProvider.notifier)
          .exportDocument(doc);
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      if (saved) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Documento guardado')),
        );
      }
    } on DocumentFailure catch (e) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('No se pudo descargar el documento')),
        );
    }
  }

  Future<void> _showPreviewDialog(
    BuildContext context,
    DocumentModel doc,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _DocumentPreviewDialog(document: doc),
    );
  }

  Future<void> _showEditDialog(
    BuildContext context,
    DocumentModel doc,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EditDocumentDialog(
        document: doc,
        onSubmit: (input) => ref
            .read(documentsControllerProvider.notifier)
            .updateDocument(documentId: doc.id, input: input),
      ),
    );
  }

  Future<void> _confirmDeleteDocument(
    BuildContext context,
    DocumentModel doc,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar documento'),
        content: Text('¿Deseas eliminar "${doc.title}"?'),
        actions: [
          TextButton(
            key: const Key('cancel_delete_document_button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm_delete_document_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(this.context);
    try {
      await ref
          .read(documentsControllerProvider.notifier)
          .deleteDocument(doc);
    } on DocumentFailure catch (e) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('No se pudo eliminar el documento')),
        );
    }
  }
}

class _EditDocumentDialog extends StatefulWidget {
  const _EditDocumentDialog({required this.document, required this.onSubmit});

  final DocumentModel document;
  final Future<void> Function(UpdateDocumentInput input) onSubmit;

  @override
  State<_EditDocumentDialog> createState() => _EditDocumentDialogState();
}

class _EditDocumentDialogState extends State<_EditDocumentDialog> {
  late final TextEditingController _titleController;
  late DocumentCategory _category;
  String? _error;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.document.title);
    _category = widget.document.category;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'El título del documento es obligatorio');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onSubmit(
        UpdateDocumentInput(title: title, category: _category),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } on DocumentFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo actualizar el documento';
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return AlertDialog(
      title: const Text('Editar documento'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('document_title_input'),
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Título'),
              enabled: !_isSaving,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<DocumentCategory>(
              key: const Key('document_category_dropdown'),
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                for (final category in DocumentCategory.values)
                  DropdownMenuItem(
                    value: category,
                    child: Text(category.label),
                  ),
              ],
              onChanged: _isSaving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _category = value);
                      }
                    },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const Key('document_form_error'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('cancel_document_button'),
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_document_button'),
          onPressed: _isSaving ? null : _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _DocumentPreviewDialog extends ConsumerStatefulWidget {
  const _DocumentPreviewDialog({required this.document});

  final DocumentModel document;

  @override
  ConsumerState<_DocumentPreviewDialog> createState() =>
      _DocumentPreviewDialogState();
}

class _DocumentPreviewDialogState
    extends ConsumerState<_DocumentPreviewDialog> {
  Uint8List? _bytes;
  bool _isLoading = false;
  bool _isExporting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.document.isImage) {
      _loadImage();
    }
  }

  Future<void> _loadImage() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final bytes = await ref
          .read(documentsControllerProvider.notifier)
          .downloadDocumentBytes(widget.document);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _isLoading = false;
      });
    } on DocumentFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo cargar la vista previa del documento';
        _isLoading = false;
      });
    }
  }

  Future<void> _download() async {
    setState(() {
      _isExporting = true;
      _error = null;
    });
    try {
      await ref
          .read(documentsControllerProvider.notifier)
          .exportDocument(widget.document, preloadedBytes: _bytes);
      if (!mounted) return;
      setState(() => _isExporting = false);
    } on DocumentFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isExporting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo descargar el documento';
        _isExporting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.document;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final createdAt = doc.createdAt;
    final dateText = createdAt == null
        ? null
        : '${createdAt.day.toString().padLeft(2, '0')}/'
              '${createdAt.month.toString().padLeft(2, '0')}/'
              '${createdAt.year}';

    return AlertDialog(
      title: Text(doc.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    doc.category.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (dateText != null)
                  Text(
                    dateText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (doc.isImage) ...[
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_bytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    _bytes!,
                    key: const Key('document_preview_image'),
                    fit: BoxFit.contain,
                  ),
                ),
            ] else
              Container(
                key: const Key('document_preview_metadata'),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 36,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Archivo ${doc.fileExtensionLabel}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Descarga el archivo para abrirlo en tu dispositivo.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const Key('document_preview_error'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('close_preview_button'),
          onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton.icon(
          key: const Key('preview_download_button'),
          onPressed: _isLoading || _isExporting ? null : _download,
          icon: const Icon(Icons.download_outlined),
          label: const Text('Descargar'),
        ),
      ],
    );
  }
}

class _UploadDocumentDialog extends ConsumerStatefulWidget {
  const _UploadDocumentDialog({required this.onSubmit});

  final Future<void> Function(UploadDocumentInput input) onSubmit;

  @override
  ConsumerState<_UploadDocumentDialog> createState() =>
      _UploadDocumentDialogState();
}

class _UploadDocumentDialogState extends ConsumerState<_UploadDocumentDialog> {
  final _titleController = TextEditingController();
  DocumentCategory _category = DocumentCategory.other;
  PickedDocumentFile? _pickedFile;
  String? _error;
  bool _isSaving = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final picked = await ref.read(documentFilePickerProvider).pickDocument();
      if (picked == null || !mounted) return;
      setState(() {
        _pickedFile = picked;
        _error = null;
        if (_titleController.text.trim().isEmpty) {
          _titleController.text = picked.baseNameWithoutExtension;
        }
      });
    } on DocumentFailure catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final file = _pickedFile;
    if (title.isEmpty) {
      setState(() => _error = 'El título del documento es obligatorio');
      return;
    }
    if (file == null) {
      setState(() => _error = 'Debes seleccionar un archivo');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onSubmit(
        UploadDocumentInput(
          title: title,
          category: _category,
          fileName: file.name,
          fileBytes: file.bytes,
          contentType: file.contentType,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } on DocumentFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo subir el documento';
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final selectedFile = _pickedFile;

    return AlertDialog(
      title: const Text('Subir documento'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              key: const Key('document_pick_file_button'),
              onPressed: _isSaving ? null : _pickFile,
              icon: const Icon(Icons.attach_file),
              label: Text(
                selectedFile == null ? 'Seleccionar archivo' : 'Cambiar archivo',
              ),
            ),
            if (selectedFile != null) ...[
              const SizedBox(height: 8),
              Text(
                selectedFile.name,
                key: const Key('document_selected_file_name'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('document_title_input'),
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Título',
                hintText: 'Ej. Póliza de seguro 2026',
              ),
              enabled: !_isSaving,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<DocumentCategory>(
              key: const Key('document_category_dropdown'),
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                for (final category in DocumentCategory.values)
                  DropdownMenuItem(
                    value: category,
                    child: Text(category.label),
                  ),
              ],
              onChanged: _isSaving
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _category = value);
                      }
                    },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: const Key('document_form_error'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('cancel_document_button'),
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_document_button'),
          onPressed: _isSaving ? null : _submit,
          child: const Text('Subir'),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    super.key,
    required this.document,
    required this.onPreview,
    required this.onDownload,
    required this.onEdit,
    required this.onDelete,
  });

  final DocumentModel document;
  final VoidCallback onPreview;
  final VoidCallback onDownload;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final createdAt = document.createdAt;
    final dateText = createdAt == null
        ? null
        : '${createdAt.day.toString().padLeft(2, '0')}/'
              '${createdAt.month.toString().padLeft(2, '0')}/'
              '${createdAt.year}';

    return Card(
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 8, 6),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    document.fileExtensionLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        document.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              document.category.label,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (dateText != null)
                            Text(
                              dateText,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  key: Key('document_preview_${document.id}'),
                  tooltip: 'Vista previa',
                  visualDensity: VisualDensity.compact,
                  onPressed: onPreview,
                  icon: const Icon(Icons.visibility_outlined, size: 20),
                ),
                IconButton(
                  key: Key('document_download_${document.id}'),
                  tooltip: 'Descargar',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDownload,
                  icon: const Icon(Icons.download_outlined, size: 20),
                ),
                IconButton(
                  key: Key('document_edit_${document.id}'),
                  tooltip: 'Editar',
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  key: Key('document_delete_${document.id}'),
                  tooltip: 'Eliminar',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: colors.error,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
