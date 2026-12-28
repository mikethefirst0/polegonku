import 'dart:io';

import 'package:archive/archive_io.dart';

/// Destination for the files of a JSON backup archive.
abstract class BackupArchiveSink {
  Future<void> addBytes(String name, List<int> bytes);

  Future<void> addFile(String name, File file);

  Future<void> close();

  Future<void> abort();
}

/// In-memory sink used by the manual export and by existing tests.
class MemoryArchiveSink implements BackupArchiveSink {
  MemoryArchiveSink([Archive? archive]) : archive = archive ?? Archive();

  final Archive archive;
  bool _closed = false;

  @override
  Future<void> addBytes(String name, List<int> bytes) async {
    if (_closed) throw StateError('Archive sink is already closed');
    archive.addFile(ArchiveFile.bytes(name, bytes));
  }

  @override
  Future<void> addFile(String name, File file) async {
    if (_closed) throw StateError('Archive sink is already closed');
    final bytes = await file.readAsBytes();
    archive.addFile(ArchiveFile.bytes(name, bytes));
  }

  @override
  Future<void> close() async {
    _closed = true;
  }

  @override
  Future<void> abort() async {
    _closed = true;
  }
}

/// Streaming ZIP sink writing directly to a file with [ZipFileEncoder].
class ZipFileSink implements BackupArchiveSink {
  ZipFileSink(this.file) {
    _encoder.create(file.path);
  }

  final File file;
  final ZipFileEncoder _encoder = ZipFileEncoder();
  bool _closed = false;
  bool _failed = false;

  @override
  Future<void> addBytes(String name, List<int> bytes) async {
    _ensureOpen();
    try {
      _encoder.addArchiveFile(ArchiveFile.bytes(name, bytes));
    } catch (_) {
      await abort();
      rethrow;
    }
  }

  @override
  Future<void> addFile(String name, File source) async {
    _ensureOpen();
    try {
      await _encoder.addFile(source, name);
    } catch (_) {
      await abort();
      rethrow;
    }
  }

  void _ensureOpen() {
    if (_closed || _failed) {
      throw StateError('Archive sink is already closed');
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    if (_failed) {
      _closed = true;
      return;
    }
    try {
      await _encoder.close();
      _closed = true;
    } catch (_) {
      await abort();
      rethrow;
    }
  }

  @override
  Future<void> abort() async {
    if (_closed) return;
    _failed = true;
    _closed = true;
    try {
      await _encoder.close();
    } catch (_) {
      // The encoder may already be in a broken state; removing the partial
      // file is the important part.
    }
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best effort cleanup of a failed archive.
    }
  }
}
