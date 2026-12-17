import 'package:anveshana/suite.dart';
import 'package:artha/suite.dart';
import 'package:bhojana/suite.dart';
import 'package:brahma_core/brahma_core.dart';
import 'package:flutter/material.dart';
import 'package:udyoga/suite.dart';
import 'package:vahana/suite.dart';
import 'package:vani/suite.dart';
import 'package:vidya/suite.dart';

/// The apps the suite hosts, in home-screen order. A new app joins with its
/// subtree in ../apps, a path dependency in pubspec.yaml and a line here.
final suiteApps = <SuiteApp>[
  arthaSuite,
  udyogaSuite,
  anveshanaSuite,
  vahanaSuite,
  vidyaSuite,
  bhojanaSuite,
  vaniSuite,
];

/// Bundled versions of each built-in suite app (kept in sync with `apps/*/pubspec.yaml`
/// and verified by `app/test/managed_apps_test.dart`).
const suiteAppVersions = <String, String>{
  'artha': '0.2.0-beta.15',
  'udyoga': '0.12.3',
  'anveshana': '0.17.0',
  'vahana': '0.2.1',
  'vidya': '0.6.1',
  'bhojana': '0.9.1',
  'vani': '0.2.0',
};

/// A companion Brahma app managed directly inside the Brahma Suite
/// (downloaded, verified, installed, updated, launched, and uninstalled in-app).
class LinkedApp {
  const LinkedApp({
    required this.id,
    required this.name,
    required this.tagline,
    required this.icon,
    required this.color,
    required this.page,
    this.repo,
    this.updateKeys = const [],
  });

  /// Stable lowercase identifier used for managed install folders and registry keys.
  final String id;
  final String name;
  final String tagline;
  final IconData icon;
  final Color color;
  final Uri page;

  /// Optional GitHub `owner/repo` slug used to check and install releases.
  final String? repo;

  /// Optional base64 Ed25519 public keys used to verify `SHA256SUMS.txt.sig`.
  /// When non-empty, Brahma refuses any release whose checksums do not verify.
  final List<String> updateKeys;
}

const _ownerSlug = 'sudharamachandranrajeev';
const _owner = 'https://github.com/$_ownerSlug';

/// The companion Brahma apps, in home-screen order after [suiteApps].
final linkedApps = <LinkedApp>[
  LinkedApp(
    id: 'vastra',
    name: 'Vastra',
    tagline: 'Fashion and personal care',
    icon: Icons.checkroom_outlined,
    color: const Color(0xFFB0507A),
    page: Uri.parse('$_owner/vastra-fashion-finds/releases'),
    repo: '$_ownerSlug/vastra-fashion-finds',
  ),
  LinkedApp(
    id: 'arogya',
    name: 'Arogya',
    tagline: 'Health records',
    icon: Icons.medical_services_outlined,
    color: const Color(0xFF2E8B7A),
    page: Uri.parse('$_owner/arogya-health-records-ehr/releases'),
    repo: '$_ownerSlug/arogya-health-records-ehr',
  ),
  LinkedApp(
    id: 'bhandara',
    name: 'Bhandara',
    tagline: 'Storage and disk health',
    icon: Icons.storage_outlined,
    color: const Color(0xFF5B6BB0),
    page: Uri.parse('$_owner/bhandara-storage-monitor/releases'),
    repo: '$_ownerSlug/bhandara-storage-monitor',
  ),
  LinkedApp(
    id: 'ganana',
    name: 'Ganana',
    tagline: 'AI tokens, costs and limits',
    icon: Icons.data_usage_outlined,
    color: const Color(0xFFB07A2E),
    page: Uri.parse('$_owner/ganana-ai-usage-tracker/releases'),
    repo: '$_ownerSlug/ganana-ai-usage-tracker',
  ),
  LinkedApp(
    id: 'kosha',
    name: 'Kosha',
    tagline: 'Encrypted files and cross-device sync',
    icon: Icons.cloud_sync_outlined,
    color: const Color(0xFF3F7FA6),
    page: Uri.parse('$_owner/kosha-sync-manager/releases'),
    repo: '$_ownerSlug/kosha-sync-manager',
  ),
  LinkedApp(
    id: 'sachiva',
    name: 'Sachiva',
    tagline: 'A calm desk assistant for admin work',
    icon: Icons.inbox_outlined,
    color: const Color(0xFF5A7D6B),
    page: Uri.parse('$_owner/sachiva/releases'),
    repo: '$_ownerSlug/sachiva',
  ),
  LinkedApp(
    id: 'samriddhi',
    name: 'Samriddhi',
    tagline: 'See where your money stands',
    icon: Icons.account_balance_outlined,
    color: const Color(0xFF2B7A5B),
    page: Uri.parse('$_owner/samriddhi-wealth-manager/releases'),
    repo: '$_ownerSlug/samriddhi-wealth-manager',
  ),
  LinkedApp(
    id: 'nidhi',
    name: 'Nidhi',
    tagline: 'Private wealth file for personal finance',
    icon: Icons.savings_outlined,
    color: const Color(0xFF8C6239),
    page: Uri.parse('$_owner/nidhi-wealth-file/releases'),
    repo: '$_ownerSlug/nidhi-wealth-file',
  ),
  LinkedApp(
    id: 'paattu',
    name: 'Paattu',
    tagline: 'Free and ad-free music player',
    icon: Icons.music_note_outlined,
    color: const Color(0xFF7B4CA0),
    page: Uri.parse('$_owner/paattu/releases'),
    repo: '$_ownerSlug/paattu',
  ),
  LinkedApp(
    id: 'chithram',
    name: 'Chithram',
    tagline: 'Watch YouTube, live TV and torrents',
    icon: Icons.live_tv_outlined,
    color: const Color(0xFFC04B3E),
    page: Uri.parse('$_owner/chithram/releases'),
    repo: '$_ownerSlug/chithram',
  ),
];
