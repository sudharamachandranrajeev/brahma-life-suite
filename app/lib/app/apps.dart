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

/// A Brahma app that runs on its own rather than inside the suite (it is not
/// a Flutter app on brahma_core yet). Its home-screen card opens [page],
/// where it can be downloaded.
class LinkedApp {
  const LinkedApp({
    required this.name,
    required this.tagline,
    required this.icon,
    required this.color,
    required this.page,
    this.repo,
  });

  final String name;
  final String tagline;
  final IconData icon;
  final Color color;
  final Uri page;

  /// Optional GitHub `owner/repo` slug used to check the newest release tag.
  final String? repo;
}

const _ownerSlug = 'sudharamachandranrajeev';
const _owner = 'https://github.com/$_ownerSlug';

/// The linked apps, in home-screen order after [suiteApps].
final linkedApps = <LinkedApp>[
  LinkedApp(
    name: 'Vastra',
    tagline: 'Fashion and personal care',
    icon: Icons.checkroom_outlined,
    color: const Color(0xFFB0507A),
    page: Uri.parse('$_owner/vastra-fashion-finds/releases'),
    repo: '$_ownerSlug/vastra-fashion-finds',
  ),
  LinkedApp(
    name: 'Arogya',
    tagline: 'Health records',
    icon: Icons.medical_services_outlined,
    color: const Color(0xFF2E8B7A),
    page: Uri.parse('$_owner/arogya-health-records-ehr/releases'),
    repo: '$_ownerSlug/arogya-health-records-ehr',
  ),
  LinkedApp(
    name: 'Bhandara',
    tagline: 'Storage and disk health',
    icon: Icons.storage_outlined,
    color: const Color(0xFF5B6BB0),
    page: Uri.parse('$_owner/bhandara-storage-monitor/releases'),
    repo: '$_ownerSlug/bhandara-storage-monitor',
  ),
  // No release yet, so the card opens the repository.
  LinkedApp(
    name: 'Ganana',
    tagline: 'AI tokens, costs and limits',
    icon: Icons.data_usage_outlined,
    color: const Color(0xFFB07A2E),
    page: Uri.parse('$_owner/ganana-ai-usage-tracker'),
    repo: '$_ownerSlug/ganana-ai-usage-tracker',
  ),
  LinkedApp(
    name: 'Kosha',
    tagline: 'Encrypted files and cross-device sync',
    icon: Icons.cloud_sync_outlined,
    color: const Color(0xFF3F7FA6),
    page: Uri.parse('$_owner/kosha-sync-manager/releases'),
    repo: '$_ownerSlug/kosha-sync-manager',
  ),
  LinkedApp(
    name: 'Sachiva',
    tagline: 'A calm desk assistant for admin work',
    icon: Icons.inbox_outlined,
    color: const Color(0xFF5A7D6B),
    page: Uri.parse('$_owner/sachiva/releases'),
    repo: '$_ownerSlug/sachiva',
  ),
  LinkedApp(
    name: 'Samriddhi',
    tagline: 'See where your money stands',
    icon: Icons.account_balance_outlined,
    color: const Color(0xFF2B7A5B),
    page: Uri.parse('$_owner/samriddhi-wealth-manager/releases'),
    repo: '$_ownerSlug/samriddhi-wealth-manager',
  ),
  LinkedApp(
    name: 'Nidhi',
    tagline: 'Private wealth file for personal finance',
    icon: Icons.savings_outlined,
    color: const Color(0xFF8C6239),
    page: Uri.parse('$_owner/nidhi-wealth-file/releases'),
    repo: '$_ownerSlug/nidhi-wealth-file',
  ),
  LinkedApp(
    name: 'Paattu',
    tagline: 'Free and ad-free music player',
    icon: Icons.music_note_outlined,
    color: const Color(0xFF7B4CA0),
    page: Uri.parse('$_owner/paattu/releases'),
    repo: '$_ownerSlug/paattu',
  ),
  LinkedApp(
    name: 'Chithram',
    tagline: 'Watch YouTube, live TV and torrents',
    icon: Icons.live_tv_outlined,
    color: const Color(0xFFC04B3E),
    page: Uri.parse('$_owner/chithram/releases'),
    repo: '$_ownerSlug/chithram',
  ),
];
