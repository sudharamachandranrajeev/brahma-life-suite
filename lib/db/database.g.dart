// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $LearnProgramsTable extends LearnPrograms with TableInfo<$LearnProgramsTable, Program> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnProgramsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _goalMeta = const VerificationMeta('goal');
  @override
  late final GeneratedColumn<String> goal = GeneratedColumn<String>(
    'goal',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('active'),
  );
  static const VerificationMeta _startedMeta = const VerificationMeta('started');
  @override
  late final GeneratedColumn<String> started = GeneratedColumn<String>(
    'started',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetMeta = const VerificationMeta('target');
  @override
  late final GeneratedColumn<String> target = GeneratedColumn<String>(
    'target',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, title, goal, status, started, target, role];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_programs';
  @override
  VerificationContext validateIntegrity(Insertable<Program> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('goal')) {
      context.handle(_goalMeta, goal.isAcceptableOrUnknown(data['goal']!, _goalMeta));
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta, status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    }
    if (data.containsKey('started')) {
      context.handle(_startedMeta, started.isAcceptableOrUnknown(data['started']!, _startedMeta));
    } else if (isInserting) {
      context.missing(_startedMeta);
    }
    if (data.containsKey('target')) {
      context.handle(_targetMeta, target.isAcceptableOrUnknown(data['target']!, _targetMeta));
    }
    if (data.containsKey('role')) {
      context.handle(_roleMeta, role.isAcceptableOrUnknown(data['role']!, _roleMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Program map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Program(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      goal: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}goal'])!,
      status: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}status'])!,
      started: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}started'])!,
      target: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}target']),
      role: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}role'])!,
    );
  }

  @override
  $LearnProgramsTable createAlias(String alias) {
    return $LearnProgramsTable(attachedDatabase, alias);
  }
}

class Program extends DataClass implements Insertable<Program> {
  final String id;
  final String hlc;
  final bool deleted;
  final String title;
  final String goal;

  /// active | paused | done
  final String status;
  final String started;
  final String? target;

  /// The job role a plan from Udyoga is for ("IT Trainer"), '' otherwise.
  final String role;
  const Program({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.title,
    required this.goal,
    required this.status,
    required this.started,
    this.target,
    required this.role,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['title'] = Variable<String>(title);
    map['goal'] = Variable<String>(goal);
    map['status'] = Variable<String>(status);
    map['started'] = Variable<String>(started);
    if (!nullToAbsent || target != null) {
      map['target'] = Variable<String>(target);
    }
    map['role'] = Variable<String>(role);
    return map;
  }

  LearnProgramsCompanion toCompanion(bool nullToAbsent) {
    return LearnProgramsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      title: Value(title),
      goal: Value(goal),
      status: Value(status),
      started: Value(started),
      target: target == null && nullToAbsent ? const Value.absent() : Value(target),
      role: Value(role),
    );
  }

  factory Program.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Program(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      title: serializer.fromJson<String>(json['title']),
      goal: serializer.fromJson<String>(json['goal']),
      status: serializer.fromJson<String>(json['status']),
      started: serializer.fromJson<String>(json['started']),
      target: serializer.fromJson<String?>(json['target']),
      role: serializer.fromJson<String>(json['role']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'title': serializer.toJson<String>(title),
      'goal': serializer.toJson<String>(goal),
      'status': serializer.toJson<String>(status),
      'started': serializer.toJson<String>(started),
      'target': serializer.toJson<String?>(target),
      'role': serializer.toJson<String>(role),
    };
  }

  Program copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? title,
    String? goal,
    String? status,
    String? started,
    Value<String?> target = const Value.absent(),
    String? role,
  }) => Program(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    title: title ?? this.title,
    goal: goal ?? this.goal,
    status: status ?? this.status,
    started: started ?? this.started,
    target: target.present ? target.value : this.target,
    role: role ?? this.role,
  );
  Program copyWithCompanion(LearnProgramsCompanion data) {
    return Program(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      title: data.title.present ? data.title.value : this.title,
      goal: data.goal.present ? data.goal.value : this.goal,
      status: data.status.present ? data.status.value : this.status,
      started: data.started.present ? data.started.value : this.started,
      target: data.target.present ? data.target.value : this.target,
      role: data.role.present ? data.role.value : this.role,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Program(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('goal: $goal, ')
          ..write('status: $status, ')
          ..write('started: $started, ')
          ..write('target: $target, ')
          ..write('role: $role')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, title, goal, status, started, target, role);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Program &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.title == this.title &&
          other.goal == this.goal &&
          other.status == this.status &&
          other.started == this.started &&
          other.target == this.target &&
          other.role == this.role);
}

class LearnProgramsCompanion extends UpdateCompanion<Program> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> title;
  final Value<String> goal;
  final Value<String> status;
  final Value<String> started;
  final Value<String?> target;
  final Value<String> role;
  final Value<int> rowid;
  const LearnProgramsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.title = const Value.absent(),
    this.goal = const Value.absent(),
    this.status = const Value.absent(),
    this.started = const Value.absent(),
    this.target = const Value.absent(),
    this.role = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnProgramsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String title,
    this.goal = const Value.absent(),
    this.status = const Value.absent(),
    required String started,
    this.target = const Value.absent(),
    this.role = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       started = Value(started);
  static Insertable<Program> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? title,
    Expression<String>? goal,
    Expression<String>? status,
    Expression<String>? started,
    Expression<String>? target,
    Expression<String>? role,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (title != null) 'title': title,
      if (goal != null) 'goal': goal,
      if (status != null) 'status': status,
      if (started != null) 'started': started,
      if (target != null) 'target': target,
      if (role != null) 'role': role,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnProgramsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? title,
    Value<String>? goal,
    Value<String>? status,
    Value<String>? started,
    Value<String?>? target,
    Value<String>? role,
    Value<int>? rowid,
  }) {
    return LearnProgramsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      title: title ?? this.title,
      goal: goal ?? this.goal,
      status: status ?? this.status,
      started: started ?? this.started,
      target: target ?? this.target,
      role: role ?? this.role,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (goal.present) {
      map['goal'] = Variable<String>(goal.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (started.present) {
      map['started'] = Variable<String>(started.value);
    }
    if (target.present) {
      map['target'] = Variable<String>(target.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnProgramsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('goal: $goal, ')
          ..write('status: $status, ')
          ..write('started: $started, ')
          ..write('target: $target, ')
          ..write('role: $role, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnCoursesTable extends LearnCourses with TableInfo<$LearnCoursesTable, Course> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnCoursesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _programIdMeta = const VerificationMeta('programId');
  @override
  late final GeneratedColumn<String> programId = GeneratedColumn<String>(
    'program_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerMeta = const VerificationMeta('provider');
  @override
  late final GeneratedColumn<String> provider = GeneratedColumn<String>(
    'provider',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('course'),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('planned'),
  );
  static const VerificationMeta _hoursMeta = const VerificationMeta('hours');
  @override
  late final GeneratedColumn<int> hours = GeneratedColumn<int>(
    'hours',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _dueMeta = const VerificationMeta('due');
  @override
  late final GeneratedColumn<String> due = GeneratedColumn<String>(
    'due',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _finishedMeta = const VerificationMeta('finished');
  @override
  late final GeneratedColumn<String> finished = GeneratedColumn<String>(
    'finished',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _addedMeta = const VerificationMeta('added');
  @override
  late final GeneratedColumn<String> added = GeneratedColumn<String>(
    'added',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    programId,
    title,
    provider,
    url,
    kind,
    status,
    hours,
    due,
    finished,
    added,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_courses';
  @override
  VerificationContext validateIntegrity(Insertable<Course> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('program_id')) {
      context.handle(_programIdMeta, programId.isAcceptableOrUnknown(data['program_id']!, _programIdMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('provider')) {
      context.handle(_providerMeta, provider.isAcceptableOrUnknown(data['provider']!, _providerMeta));
    }
    if (data.containsKey('url')) {
      context.handle(_urlMeta, url.isAcceptableOrUnknown(data['url']!, _urlMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta, status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    }
    if (data.containsKey('hours')) {
      context.handle(_hoursMeta, hours.isAcceptableOrUnknown(data['hours']!, _hoursMeta));
    }
    if (data.containsKey('due')) {
      context.handle(_dueMeta, due.isAcceptableOrUnknown(data['due']!, _dueMeta));
    }
    if (data.containsKey('finished')) {
      context.handle(_finishedMeta, finished.isAcceptableOrUnknown(data['finished']!, _finishedMeta));
    }
    if (data.containsKey('added')) {
      context.handle(_addedMeta, added.isAcceptableOrUnknown(data['added']!, _addedMeta));
    } else if (isInserting) {
      context.missing(_addedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Course map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Course(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      programId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}program_id']),
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      provider: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}provider'])!,
      url: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}url'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      status: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}status'])!,
      hours: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}hours'])!,
      due: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}due']),
      finished: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}finished']),
      added: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}added'])!,
    );
  }

  @override
  $LearnCoursesTable createAlias(String alias) {
    return $LearnCoursesTable(attachedDatabase, alias);
  }
}

class Course extends DataClass implements Insertable<Course> {
  final String id;
  final String hlc;
  final bool deleted;
  final String? programId;
  final String title;
  final String provider;
  final String url;

  /// course | book | certification | degree | project | practice
  final String kind;

  /// planned | doing | done | dropped
  final String status;

  /// Estimated hours to finish.
  final int hours;
  final String? due;
  final String? finished;
  final String added;
  const Course({
    required this.id,
    required this.hlc,
    required this.deleted,
    this.programId,
    required this.title,
    required this.provider,
    required this.url,
    required this.kind,
    required this.status,
    required this.hours,
    this.due,
    this.finished,
    required this.added,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    if (!nullToAbsent || programId != null) {
      map['program_id'] = Variable<String>(programId);
    }
    map['title'] = Variable<String>(title);
    map['provider'] = Variable<String>(provider);
    map['url'] = Variable<String>(url);
    map['kind'] = Variable<String>(kind);
    map['status'] = Variable<String>(status);
    map['hours'] = Variable<int>(hours);
    if (!nullToAbsent || due != null) {
      map['due'] = Variable<String>(due);
    }
    if (!nullToAbsent || finished != null) {
      map['finished'] = Variable<String>(finished);
    }
    map['added'] = Variable<String>(added);
    return map;
  }

  LearnCoursesCompanion toCompanion(bool nullToAbsent) {
    return LearnCoursesCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      programId: programId == null && nullToAbsent ? const Value.absent() : Value(programId),
      title: Value(title),
      provider: Value(provider),
      url: Value(url),
      kind: Value(kind),
      status: Value(status),
      hours: Value(hours),
      due: due == null && nullToAbsent ? const Value.absent() : Value(due),
      finished: finished == null && nullToAbsent ? const Value.absent() : Value(finished),
      added: Value(added),
    );
  }

  factory Course.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Course(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      programId: serializer.fromJson<String?>(json['programId']),
      title: serializer.fromJson<String>(json['title']),
      provider: serializer.fromJson<String>(json['provider']),
      url: serializer.fromJson<String>(json['url']),
      kind: serializer.fromJson<String>(json['kind']),
      status: serializer.fromJson<String>(json['status']),
      hours: serializer.fromJson<int>(json['hours']),
      due: serializer.fromJson<String?>(json['due']),
      finished: serializer.fromJson<String?>(json['finished']),
      added: serializer.fromJson<String>(json['added']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'programId': serializer.toJson<String?>(programId),
      'title': serializer.toJson<String>(title),
      'provider': serializer.toJson<String>(provider),
      'url': serializer.toJson<String>(url),
      'kind': serializer.toJson<String>(kind),
      'status': serializer.toJson<String>(status),
      'hours': serializer.toJson<int>(hours),
      'due': serializer.toJson<String?>(due),
      'finished': serializer.toJson<String?>(finished),
      'added': serializer.toJson<String>(added),
    };
  }

  Course copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    Value<String?> programId = const Value.absent(),
    String? title,
    String? provider,
    String? url,
    String? kind,
    String? status,
    int? hours,
    Value<String?> due = const Value.absent(),
    Value<String?> finished = const Value.absent(),
    String? added,
  }) => Course(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    programId: programId.present ? programId.value : this.programId,
    title: title ?? this.title,
    provider: provider ?? this.provider,
    url: url ?? this.url,
    kind: kind ?? this.kind,
    status: status ?? this.status,
    hours: hours ?? this.hours,
    due: due.present ? due.value : this.due,
    finished: finished.present ? finished.value : this.finished,
    added: added ?? this.added,
  );
  Course copyWithCompanion(LearnCoursesCompanion data) {
    return Course(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      programId: data.programId.present ? data.programId.value : this.programId,
      title: data.title.present ? data.title.value : this.title,
      provider: data.provider.present ? data.provider.value : this.provider,
      url: data.url.present ? data.url.value : this.url,
      kind: data.kind.present ? data.kind.value : this.kind,
      status: data.status.present ? data.status.value : this.status,
      hours: data.hours.present ? data.hours.value : this.hours,
      due: data.due.present ? data.due.value : this.due,
      finished: data.finished.present ? data.finished.value : this.finished,
      added: data.added.present ? data.added.value : this.added,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Course(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('title: $title, ')
          ..write('provider: $provider, ')
          ..write('url: $url, ')
          ..write('kind: $kind, ')
          ..write('status: $status, ')
          ..write('hours: $hours, ')
          ..write('due: $due, ')
          ..write('finished: $finished, ')
          ..write('added: $added')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    hlc,
    deleted,
    programId,
    title,
    provider,
    url,
    kind,
    status,
    hours,
    due,
    finished,
    added,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Course &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.programId == this.programId &&
          other.title == this.title &&
          other.provider == this.provider &&
          other.url == this.url &&
          other.kind == this.kind &&
          other.status == this.status &&
          other.hours == this.hours &&
          other.due == this.due &&
          other.finished == this.finished &&
          other.added == this.added);
}

class LearnCoursesCompanion extends UpdateCompanion<Course> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String?> programId;
  final Value<String> title;
  final Value<String> provider;
  final Value<String> url;
  final Value<String> kind;
  final Value<String> status;
  final Value<int> hours;
  final Value<String?> due;
  final Value<String?> finished;
  final Value<String> added;
  final Value<int> rowid;
  const LearnCoursesCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    this.title = const Value.absent(),
    this.provider = const Value.absent(),
    this.url = const Value.absent(),
    this.kind = const Value.absent(),
    this.status = const Value.absent(),
    this.hours = const Value.absent(),
    this.due = const Value.absent(),
    this.finished = const Value.absent(),
    this.added = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnCoursesCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    required String title,
    this.provider = const Value.absent(),
    this.url = const Value.absent(),
    this.kind = const Value.absent(),
    this.status = const Value.absent(),
    this.hours = const Value.absent(),
    this.due = const Value.absent(),
    this.finished = const Value.absent(),
    required String added,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       added = Value(added);
  static Insertable<Course> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? programId,
    Expression<String>? title,
    Expression<String>? provider,
    Expression<String>? url,
    Expression<String>? kind,
    Expression<String>? status,
    Expression<int>? hours,
    Expression<String>? due,
    Expression<String>? finished,
    Expression<String>? added,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (programId != null) 'program_id': programId,
      if (title != null) 'title': title,
      if (provider != null) 'provider': provider,
      if (url != null) 'url': url,
      if (kind != null) 'kind': kind,
      if (status != null) 'status': status,
      if (hours != null) 'hours': hours,
      if (due != null) 'due': due,
      if (finished != null) 'finished': finished,
      if (added != null) 'added': added,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnCoursesCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String?>? programId,
    Value<String>? title,
    Value<String>? provider,
    Value<String>? url,
    Value<String>? kind,
    Value<String>? status,
    Value<int>? hours,
    Value<String?>? due,
    Value<String?>? finished,
    Value<String>? added,
    Value<int>? rowid,
  }) {
    return LearnCoursesCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      programId: programId ?? this.programId,
      title: title ?? this.title,
      provider: provider ?? this.provider,
      url: url ?? this.url,
      kind: kind ?? this.kind,
      status: status ?? this.status,
      hours: hours ?? this.hours,
      due: due ?? this.due,
      finished: finished ?? this.finished,
      added: added ?? this.added,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (programId.present) {
      map['program_id'] = Variable<String>(programId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (provider.present) {
      map['provider'] = Variable<String>(provider.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (hours.present) {
      map['hours'] = Variable<int>(hours.value);
    }
    if (due.present) {
      map['due'] = Variable<String>(due.value);
    }
    if (finished.present) {
      map['finished'] = Variable<String>(finished.value);
    }
    if (added.present) {
      map['added'] = Variable<String>(added.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnCoursesCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('title: $title, ')
          ..write('provider: $provider, ')
          ..write('url: $url, ')
          ..write('kind: $kind, ')
          ..write('status: $status, ')
          ..write('hours: $hours, ')
          ..write('due: $due, ')
          ..write('finished: $finished, ')
          ..write('added: $added, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnTopicsTable extends LearnTopics with TableInfo<$LearnTopicsTable, Topic> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnTopicsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _courseIdMeta = const VerificationMeta('courseId');
  @override
  late final GeneratedColumn<String> courseId = GeneratedColumn<String>(
    'course_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _minutesMeta = const VerificationMeta('minutes');
  @override
  late final GeneratedColumn<int> minutes = GeneratedColumn<int>(
    'minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(30),
  );
  static const VerificationMeta _ordMeta = const VerificationMeta('ord');
  @override
  late final GeneratedColumn<int> ord = GeneratedColumn<int>(
    'ord',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _doneMeta = const VerificationMeta('done');
  @override
  late final GeneratedColumn<String> done = GeneratedColumn<String>(
    'done',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _noteIdMeta = const VerificationMeta('noteId');
  @override
  late final GeneratedColumn<String> noteId = GeneratedColumn<String>(
    'note_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _criteriaMeta = const VerificationMeta('criteria');
  @override
  late final GeneratedColumn<String> criteria = GeneratedColumn<String>(
    'criteria',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _tickNoteMeta = const VerificationMeta('tickNote');
  @override
  late final GeneratedColumn<String> tickNote = GeneratedColumn<String>(
    'tick_note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    courseId,
    title,
    minutes,
    ord,
    done,
    status,
    noteId,
    criteria,
    tickNote,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_topics';
  @override
  VerificationContext validateIntegrity(Insertable<Topic> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('course_id')) {
      context.handle(_courseIdMeta, courseId.isAcceptableOrUnknown(data['course_id']!, _courseIdMeta));
    } else if (isInserting) {
      context.missing(_courseIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('minutes')) {
      context.handle(_minutesMeta, minutes.isAcceptableOrUnknown(data['minutes']!, _minutesMeta));
    }
    if (data.containsKey('ord')) {
      context.handle(_ordMeta, ord.isAcceptableOrUnknown(data['ord']!, _ordMeta));
    }
    if (data.containsKey('done')) {
      context.handle(_doneMeta, done.isAcceptableOrUnknown(data['done']!, _doneMeta));
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta, status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    }
    if (data.containsKey('note_id')) {
      context.handle(_noteIdMeta, noteId.isAcceptableOrUnknown(data['note_id']!, _noteIdMeta));
    }
    if (data.containsKey('criteria')) {
      context.handle(_criteriaMeta, criteria.isAcceptableOrUnknown(data['criteria']!, _criteriaMeta));
    }
    if (data.containsKey('tick_note')) {
      context.handle(_tickNoteMeta, tickNote.isAcceptableOrUnknown(data['tick_note']!, _tickNoteMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Topic map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Topic(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      courseId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}course_id'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      minutes: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}minutes'])!,
      ord: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}ord'])!,
      done: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}done']),
      status: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}status'])!,
      noteId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}note_id'])!,
      criteria: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}criteria'])!,
      tickNote: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}tick_note'])!,
    );
  }

  @override
  $LearnTopicsTable createAlias(String alias) {
    return $LearnTopicsTable(attachedDatabase, alias);
  }
}

class Topic extends DataClass implements Insertable<Topic> {
  final String id;
  final String hlc;
  final bool deleted;
  final String courseId;
  final String title;

  /// Estimated minutes.
  final int minutes;
  final int ord;

  /// The day it was finished, null while open. Stats and achievements
  /// count a topic as finished by this alone.
  final String? done;

  /// What the learner says about an open topic: '' (worked out from its
  /// items, see `topicStatus`), `studying` or `review`. A ticked topic is
  /// done whatever this says.
  final String status;

  /// The topic's own Markdown note (a row of [LearnNotes]), '' until made.
  final String noteId;

  /// Comma-separated ids of the program's criteria ([LearnCriteria.ref])
  /// this topic works towards: the "why it matters".
  final String criteria;

  /// The short note given when the topic was ticked before its required
  /// items were done, '' otherwise.
  final String tickNote;
  const Topic({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.courseId,
    required this.title,
    required this.minutes,
    required this.ord,
    this.done,
    required this.status,
    required this.noteId,
    required this.criteria,
    required this.tickNote,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['course_id'] = Variable<String>(courseId);
    map['title'] = Variable<String>(title);
    map['minutes'] = Variable<int>(minutes);
    map['ord'] = Variable<int>(ord);
    if (!nullToAbsent || done != null) {
      map['done'] = Variable<String>(done);
    }
    map['status'] = Variable<String>(status);
    map['note_id'] = Variable<String>(noteId);
    map['criteria'] = Variable<String>(criteria);
    map['tick_note'] = Variable<String>(tickNote);
    return map;
  }

  LearnTopicsCompanion toCompanion(bool nullToAbsent) {
    return LearnTopicsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      courseId: Value(courseId),
      title: Value(title),
      minutes: Value(minutes),
      ord: Value(ord),
      done: done == null && nullToAbsent ? const Value.absent() : Value(done),
      status: Value(status),
      noteId: Value(noteId),
      criteria: Value(criteria),
      tickNote: Value(tickNote),
    );
  }

  factory Topic.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Topic(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      courseId: serializer.fromJson<String>(json['courseId']),
      title: serializer.fromJson<String>(json['title']),
      minutes: serializer.fromJson<int>(json['minutes']),
      ord: serializer.fromJson<int>(json['ord']),
      done: serializer.fromJson<String?>(json['done']),
      status: serializer.fromJson<String>(json['status']),
      noteId: serializer.fromJson<String>(json['noteId']),
      criteria: serializer.fromJson<String>(json['criteria']),
      tickNote: serializer.fromJson<String>(json['tickNote']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'courseId': serializer.toJson<String>(courseId),
      'title': serializer.toJson<String>(title),
      'minutes': serializer.toJson<int>(minutes),
      'ord': serializer.toJson<int>(ord),
      'done': serializer.toJson<String?>(done),
      'status': serializer.toJson<String>(status),
      'noteId': serializer.toJson<String>(noteId),
      'criteria': serializer.toJson<String>(criteria),
      'tickNote': serializer.toJson<String>(tickNote),
    };
  }

  Topic copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? courseId,
    String? title,
    int? minutes,
    int? ord,
    Value<String?> done = const Value.absent(),
    String? status,
    String? noteId,
    String? criteria,
    String? tickNote,
  }) => Topic(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    courseId: courseId ?? this.courseId,
    title: title ?? this.title,
    minutes: minutes ?? this.minutes,
    ord: ord ?? this.ord,
    done: done.present ? done.value : this.done,
    status: status ?? this.status,
    noteId: noteId ?? this.noteId,
    criteria: criteria ?? this.criteria,
    tickNote: tickNote ?? this.tickNote,
  );
  Topic copyWithCompanion(LearnTopicsCompanion data) {
    return Topic(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      courseId: data.courseId.present ? data.courseId.value : this.courseId,
      title: data.title.present ? data.title.value : this.title,
      minutes: data.minutes.present ? data.minutes.value : this.minutes,
      ord: data.ord.present ? data.ord.value : this.ord,
      done: data.done.present ? data.done.value : this.done,
      status: data.status.present ? data.status.value : this.status,
      noteId: data.noteId.present ? data.noteId.value : this.noteId,
      criteria: data.criteria.present ? data.criteria.value : this.criteria,
      tickNote: data.tickNote.present ? data.tickNote.value : this.tickNote,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Topic(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('courseId: $courseId, ')
          ..write('title: $title, ')
          ..write('minutes: $minutes, ')
          ..write('ord: $ord, ')
          ..write('done: $done, ')
          ..write('status: $status, ')
          ..write('noteId: $noteId, ')
          ..write('criteria: $criteria, ')
          ..write('tickNote: $tickNote')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, hlc, deleted, courseId, title, minutes, ord, done, status, noteId, criteria, tickNote);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Topic &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.courseId == this.courseId &&
          other.title == this.title &&
          other.minutes == this.minutes &&
          other.ord == this.ord &&
          other.done == this.done &&
          other.status == this.status &&
          other.noteId == this.noteId &&
          other.criteria == this.criteria &&
          other.tickNote == this.tickNote);
}

class LearnTopicsCompanion extends UpdateCompanion<Topic> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> courseId;
  final Value<String> title;
  final Value<int> minutes;
  final Value<int> ord;
  final Value<String?> done;
  final Value<String> status;
  final Value<String> noteId;
  final Value<String> criteria;
  final Value<String> tickNote;
  final Value<int> rowid;
  const LearnTopicsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.courseId = const Value.absent(),
    this.title = const Value.absent(),
    this.minutes = const Value.absent(),
    this.ord = const Value.absent(),
    this.done = const Value.absent(),
    this.status = const Value.absent(),
    this.noteId = const Value.absent(),
    this.criteria = const Value.absent(),
    this.tickNote = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnTopicsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String courseId,
    required String title,
    this.minutes = const Value.absent(),
    this.ord = const Value.absent(),
    this.done = const Value.absent(),
    this.status = const Value.absent(),
    this.noteId = const Value.absent(),
    this.criteria = const Value.absent(),
    this.tickNote = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       courseId = Value(courseId),
       title = Value(title);
  static Insertable<Topic> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? courseId,
    Expression<String>? title,
    Expression<int>? minutes,
    Expression<int>? ord,
    Expression<String>? done,
    Expression<String>? status,
    Expression<String>? noteId,
    Expression<String>? criteria,
    Expression<String>? tickNote,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (courseId != null) 'course_id': courseId,
      if (title != null) 'title': title,
      if (minutes != null) 'minutes': minutes,
      if (ord != null) 'ord': ord,
      if (done != null) 'done': done,
      if (status != null) 'status': status,
      if (noteId != null) 'note_id': noteId,
      if (criteria != null) 'criteria': criteria,
      if (tickNote != null) 'tick_note': tickNote,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnTopicsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? courseId,
    Value<String>? title,
    Value<int>? minutes,
    Value<int>? ord,
    Value<String?>? done,
    Value<String>? status,
    Value<String>? noteId,
    Value<String>? criteria,
    Value<String>? tickNote,
    Value<int>? rowid,
  }) {
    return LearnTopicsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      courseId: courseId ?? this.courseId,
      title: title ?? this.title,
      minutes: minutes ?? this.minutes,
      ord: ord ?? this.ord,
      done: done ?? this.done,
      status: status ?? this.status,
      noteId: noteId ?? this.noteId,
      criteria: criteria ?? this.criteria,
      tickNote: tickNote ?? this.tickNote,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (courseId.present) {
      map['course_id'] = Variable<String>(courseId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (minutes.present) {
      map['minutes'] = Variable<int>(minutes.value);
    }
    if (ord.present) {
      map['ord'] = Variable<int>(ord.value);
    }
    if (done.present) {
      map['done'] = Variable<String>(done.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (noteId.present) {
      map['note_id'] = Variable<String>(noteId.value);
    }
    if (criteria.present) {
      map['criteria'] = Variable<String>(criteria.value);
    }
    if (tickNote.present) {
      map['tick_note'] = Variable<String>(tickNote.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnTopicsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('courseId: $courseId, ')
          ..write('title: $title, ')
          ..write('minutes: $minutes, ')
          ..write('ord: $ord, ')
          ..write('done: $done, ')
          ..write('status: $status, ')
          ..write('noteId: $noteId, ')
          ..write('criteria: $criteria, ')
          ..write('tickNote: $tickNote, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnItemsTable extends LearnItems with TableInfo<$LearnItemsTable, StudyItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _topicIdMeta = const VerificationMeta('topicId');
  @override
  late final GeneratedColumn<String> topicId = GeneratedColumn<String>(
    'topic_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('article'),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _licenceMeta = const VerificationMeta('licence');
  @override
  late final GeneratedColumn<String> licence = GeneratedColumn<String>(
    'licence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _minutesMeta = const VerificationMeta('minutes');
  @override
  late final GeneratedColumn<int> minutes = GeneratedColumn<int>(
    'minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _requiredMeta = const VerificationMeta('required');
  @override
  late final GeneratedColumn<bool> required = GeneratedColumn<bool>(
    'required',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("required" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _ordMeta = const VerificationMeta('ord');
  @override
  late final GeneratedColumn<int> ord = GeneratedColumn<int>(
    'ord',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _doneMeta = const VerificationMeta('done');
  @override
  late final GeneratedColumn<String> done = GeneratedColumn<String>(
    'done',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stoppedAtMeta = const VerificationMeta('stoppedAt');
  @override
  late final GeneratedColumn<String> stoppedAt = GeneratedColumn<String>(
    'stopped_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _takeawayMeta = const VerificationMeta('takeaway');
  @override
  late final GeneratedColumn<String> takeaway = GeneratedColumn<String>(
    'takeaway',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _evidenceMeta = const VerificationMeta('evidence');
  @override
  late final GeneratedColumn<String> evidence = GeneratedColumn<String>(
    'evidence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _refMeta = const VerificationMeta('ref');
  @override
  late final GeneratedColumn<String> ref = GeneratedColumn<String>(
    'ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _contentMeta = const VerificationMeta('content');
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _retiredMeta = const VerificationMeta('retired');
  @override
  late final GeneratedColumn<String> retired = GeneratedColumn<String>(
    'retired',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    topicId,
    type,
    title,
    url,
    source,
    licence,
    minutes,
    required,
    ord,
    done,
    stoppedAt,
    takeaway,
    evidence,
    ref,
    content,
    retired,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_items';
  @override
  VerificationContext validateIntegrity(Insertable<StudyItem> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('topic_id')) {
      context.handle(_topicIdMeta, topicId.isAcceptableOrUnknown(data['topic_id']!, _topicIdMeta));
    } else if (isInserting) {
      context.missing(_topicIdMeta);
    }
    if (data.containsKey('type')) {
      context.handle(_typeMeta, type.isAcceptableOrUnknown(data['type']!, _typeMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('url')) {
      context.handle(_urlMeta, url.isAcceptableOrUnknown(data['url']!, _urlMeta));
    }
    if (data.containsKey('source')) {
      context.handle(_sourceMeta, source.isAcceptableOrUnknown(data['source']!, _sourceMeta));
    }
    if (data.containsKey('licence')) {
      context.handle(_licenceMeta, licence.isAcceptableOrUnknown(data['licence']!, _licenceMeta));
    }
    if (data.containsKey('minutes')) {
      context.handle(_minutesMeta, minutes.isAcceptableOrUnknown(data['minutes']!, _minutesMeta));
    }
    if (data.containsKey('required')) {
      context.handle(_requiredMeta, required.isAcceptableOrUnknown(data['required']!, _requiredMeta));
    }
    if (data.containsKey('ord')) {
      context.handle(_ordMeta, ord.isAcceptableOrUnknown(data['ord']!, _ordMeta));
    }
    if (data.containsKey('done')) {
      context.handle(_doneMeta, done.isAcceptableOrUnknown(data['done']!, _doneMeta));
    }
    if (data.containsKey('stopped_at')) {
      context.handle(_stoppedAtMeta, stoppedAt.isAcceptableOrUnknown(data['stopped_at']!, _stoppedAtMeta));
    }
    if (data.containsKey('takeaway')) {
      context.handle(_takeawayMeta, takeaway.isAcceptableOrUnknown(data['takeaway']!, _takeawayMeta));
    }
    if (data.containsKey('evidence')) {
      context.handle(_evidenceMeta, evidence.isAcceptableOrUnknown(data['evidence']!, _evidenceMeta));
    }
    if (data.containsKey('ref')) {
      context.handle(_refMeta, ref.isAcceptableOrUnknown(data['ref']!, _refMeta));
    }
    if (data.containsKey('content')) {
      context.handle(_contentMeta, content.isAcceptableOrUnknown(data['content']!, _contentMeta));
    }
    if (data.containsKey('retired')) {
      context.handle(_retiredMeta, retired.isAcceptableOrUnknown(data['retired']!, _retiredMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StudyItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudyItem(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      topicId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}topic_id'])!,
      type: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}type'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      url: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}url'])!,
      source: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
      licence: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}licence'])!,
      minutes: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}minutes'])!,
      required: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}required'])!,
      ord: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}ord'])!,
      done: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}done']),
      stoppedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stopped_at'],
      )!,
      takeaway: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}takeaway'])!,
      evidence: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}evidence'])!,
      ref: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ref'])!,
      content: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}content'])!,
      retired: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}retired'])!,
    );
  }

  @override
  $LearnItemsTable createAlias(String alias) {
    return $LearnItemsTable(attachedDatabase, alias);
  }
}

class StudyItem extends DataClass implements Insertable<StudyItem> {
  final String id;
  final String hlc;
  final bool deleted;
  final String topicId;

  /// course | video | article | book | practice task | quiz |
  /// interview drill | note
  final String type;
  final String title;
  final String url;

  /// Where it comes from: a site, channel, publisher, or "AI".
  final String source;
  final String licence;

  /// Estimated minutes, 0 when not known.
  final int minutes;

  /// Whether the topic is earned only once this is done.
  final bool required;
  final int ord;

  /// The day it was done, null while open.
  final String? done;

  /// Where the learner stopped in a video or book ("12:30", "page 84").
  final String stoppedAt;

  /// One line in the learner's words after an article or book; the text of
  /// a note item.
  final String takeaway;

  /// A link to what a practice task produced.
  final String evidence;

  /// The plan's stable id for the item, '' for the learner's own. A plan
  /// sent again updates the item with the same ref in place.
  final String ref;

  /// More, as JSON, by type: a quiz's `questions`, a drill's `question`,
  /// `criterion`, `rubric` and `story`, a task's `instructions` and
  /// `doneWhen`. '' when there is nothing more.
  final String content;

  /// The day a plan sent again without this item, '' while it is in use. A
  /// retired item is kept (with anything the learner did on it) but no
  /// longer counts towards the topic or shows as next up. Items the learner
  /// had already done are never retired.
  final String retired;
  const StudyItem({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.topicId,
    required this.type,
    required this.title,
    required this.url,
    required this.source,
    required this.licence,
    required this.minutes,
    required this.required,
    required this.ord,
    this.done,
    required this.stoppedAt,
    required this.takeaway,
    required this.evidence,
    required this.ref,
    required this.content,
    required this.retired,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['topic_id'] = Variable<String>(topicId);
    map['type'] = Variable<String>(type);
    map['title'] = Variable<String>(title);
    map['url'] = Variable<String>(url);
    map['source'] = Variable<String>(source);
    map['licence'] = Variable<String>(licence);
    map['minutes'] = Variable<int>(minutes);
    map['required'] = Variable<bool>(required);
    map['ord'] = Variable<int>(ord);
    if (!nullToAbsent || done != null) {
      map['done'] = Variable<String>(done);
    }
    map['stopped_at'] = Variable<String>(stoppedAt);
    map['takeaway'] = Variable<String>(takeaway);
    map['evidence'] = Variable<String>(evidence);
    map['ref'] = Variable<String>(ref);
    map['content'] = Variable<String>(content);
    map['retired'] = Variable<String>(retired);
    return map;
  }

  LearnItemsCompanion toCompanion(bool nullToAbsent) {
    return LearnItemsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      topicId: Value(topicId),
      type: Value(type),
      title: Value(title),
      url: Value(url),
      source: Value(source),
      licence: Value(licence),
      minutes: Value(minutes),
      required: Value(required),
      ord: Value(ord),
      done: done == null && nullToAbsent ? const Value.absent() : Value(done),
      stoppedAt: Value(stoppedAt),
      takeaway: Value(takeaway),
      evidence: Value(evidence),
      ref: Value(ref),
      content: Value(content),
      retired: Value(retired),
    );
  }

  factory StudyItem.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudyItem(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      topicId: serializer.fromJson<String>(json['topicId']),
      type: serializer.fromJson<String>(json['type']),
      title: serializer.fromJson<String>(json['title']),
      url: serializer.fromJson<String>(json['url']),
      source: serializer.fromJson<String>(json['source']),
      licence: serializer.fromJson<String>(json['licence']),
      minutes: serializer.fromJson<int>(json['minutes']),
      required: serializer.fromJson<bool>(json['required']),
      ord: serializer.fromJson<int>(json['ord']),
      done: serializer.fromJson<String?>(json['done']),
      stoppedAt: serializer.fromJson<String>(json['stoppedAt']),
      takeaway: serializer.fromJson<String>(json['takeaway']),
      evidence: serializer.fromJson<String>(json['evidence']),
      ref: serializer.fromJson<String>(json['ref']),
      content: serializer.fromJson<String>(json['content']),
      retired: serializer.fromJson<String>(json['retired']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'topicId': serializer.toJson<String>(topicId),
      'type': serializer.toJson<String>(type),
      'title': serializer.toJson<String>(title),
      'url': serializer.toJson<String>(url),
      'source': serializer.toJson<String>(source),
      'licence': serializer.toJson<String>(licence),
      'minutes': serializer.toJson<int>(minutes),
      'required': serializer.toJson<bool>(required),
      'ord': serializer.toJson<int>(ord),
      'done': serializer.toJson<String?>(done),
      'stoppedAt': serializer.toJson<String>(stoppedAt),
      'takeaway': serializer.toJson<String>(takeaway),
      'evidence': serializer.toJson<String>(evidence),
      'ref': serializer.toJson<String>(ref),
      'content': serializer.toJson<String>(content),
      'retired': serializer.toJson<String>(retired),
    };
  }

  StudyItem copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? topicId,
    String? type,
    String? title,
    String? url,
    String? source,
    String? licence,
    int? minutes,
    bool? required,
    int? ord,
    Value<String?> done = const Value.absent(),
    String? stoppedAt,
    String? takeaway,
    String? evidence,
    String? ref,
    String? content,
    String? retired,
  }) => StudyItem(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    topicId: topicId ?? this.topicId,
    type: type ?? this.type,
    title: title ?? this.title,
    url: url ?? this.url,
    source: source ?? this.source,
    licence: licence ?? this.licence,
    minutes: minutes ?? this.minutes,
    required: required ?? this.required,
    ord: ord ?? this.ord,
    done: done.present ? done.value : this.done,
    stoppedAt: stoppedAt ?? this.stoppedAt,
    takeaway: takeaway ?? this.takeaway,
    evidence: evidence ?? this.evidence,
    ref: ref ?? this.ref,
    content: content ?? this.content,
    retired: retired ?? this.retired,
  );
  StudyItem copyWithCompanion(LearnItemsCompanion data) {
    return StudyItem(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      topicId: data.topicId.present ? data.topicId.value : this.topicId,
      type: data.type.present ? data.type.value : this.type,
      title: data.title.present ? data.title.value : this.title,
      url: data.url.present ? data.url.value : this.url,
      source: data.source.present ? data.source.value : this.source,
      licence: data.licence.present ? data.licence.value : this.licence,
      minutes: data.minutes.present ? data.minutes.value : this.minutes,
      required: data.required.present ? data.required.value : this.required,
      ord: data.ord.present ? data.ord.value : this.ord,
      done: data.done.present ? data.done.value : this.done,
      stoppedAt: data.stoppedAt.present ? data.stoppedAt.value : this.stoppedAt,
      takeaway: data.takeaway.present ? data.takeaway.value : this.takeaway,
      evidence: data.evidence.present ? data.evidence.value : this.evidence,
      ref: data.ref.present ? data.ref.value : this.ref,
      content: data.content.present ? data.content.value : this.content,
      retired: data.retired.present ? data.retired.value : this.retired,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudyItem(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('topicId: $topicId, ')
          ..write('type: $type, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('source: $source, ')
          ..write('licence: $licence, ')
          ..write('minutes: $minutes, ')
          ..write('required: $required, ')
          ..write('ord: $ord, ')
          ..write('done: $done, ')
          ..write('stoppedAt: $stoppedAt, ')
          ..write('takeaway: $takeaway, ')
          ..write('evidence: $evidence, ')
          ..write('ref: $ref, ')
          ..write('content: $content, ')
          ..write('retired: $retired')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    hlc,
    deleted,
    topicId,
    type,
    title,
    url,
    source,
    licence,
    minutes,
    required,
    ord,
    done,
    stoppedAt,
    takeaway,
    evidence,
    ref,
    content,
    retired,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudyItem &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.topicId == this.topicId &&
          other.type == this.type &&
          other.title == this.title &&
          other.url == this.url &&
          other.source == this.source &&
          other.licence == this.licence &&
          other.minutes == this.minutes &&
          other.required == this.required &&
          other.ord == this.ord &&
          other.done == this.done &&
          other.stoppedAt == this.stoppedAt &&
          other.takeaway == this.takeaway &&
          other.evidence == this.evidence &&
          other.ref == this.ref &&
          other.content == this.content &&
          other.retired == this.retired);
}

class LearnItemsCompanion extends UpdateCompanion<StudyItem> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> topicId;
  final Value<String> type;
  final Value<String> title;
  final Value<String> url;
  final Value<String> source;
  final Value<String> licence;
  final Value<int> minutes;
  final Value<bool> required;
  final Value<int> ord;
  final Value<String?> done;
  final Value<String> stoppedAt;
  final Value<String> takeaway;
  final Value<String> evidence;
  final Value<String> ref;
  final Value<String> content;
  final Value<String> retired;
  final Value<int> rowid;
  const LearnItemsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.topicId = const Value.absent(),
    this.type = const Value.absent(),
    this.title = const Value.absent(),
    this.url = const Value.absent(),
    this.source = const Value.absent(),
    this.licence = const Value.absent(),
    this.minutes = const Value.absent(),
    this.required = const Value.absent(),
    this.ord = const Value.absent(),
    this.done = const Value.absent(),
    this.stoppedAt = const Value.absent(),
    this.takeaway = const Value.absent(),
    this.evidence = const Value.absent(),
    this.ref = const Value.absent(),
    this.content = const Value.absent(),
    this.retired = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnItemsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String topicId,
    this.type = const Value.absent(),
    required String title,
    this.url = const Value.absent(),
    this.source = const Value.absent(),
    this.licence = const Value.absent(),
    this.minutes = const Value.absent(),
    this.required = const Value.absent(),
    this.ord = const Value.absent(),
    this.done = const Value.absent(),
    this.stoppedAt = const Value.absent(),
    this.takeaway = const Value.absent(),
    this.evidence = const Value.absent(),
    this.ref = const Value.absent(),
    this.content = const Value.absent(),
    this.retired = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       topicId = Value(topicId),
       title = Value(title);
  static Insertable<StudyItem> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? topicId,
    Expression<String>? type,
    Expression<String>? title,
    Expression<String>? url,
    Expression<String>? source,
    Expression<String>? licence,
    Expression<int>? minutes,
    Expression<bool>? required,
    Expression<int>? ord,
    Expression<String>? done,
    Expression<String>? stoppedAt,
    Expression<String>? takeaway,
    Expression<String>? evidence,
    Expression<String>? ref,
    Expression<String>? content,
    Expression<String>? retired,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (topicId != null) 'topic_id': topicId,
      if (type != null) 'type': type,
      if (title != null) 'title': title,
      if (url != null) 'url': url,
      if (source != null) 'source': source,
      if (licence != null) 'licence': licence,
      if (minutes != null) 'minutes': minutes,
      if (required != null) 'required': required,
      if (ord != null) 'ord': ord,
      if (done != null) 'done': done,
      if (stoppedAt != null) 'stopped_at': stoppedAt,
      if (takeaway != null) 'takeaway': takeaway,
      if (evidence != null) 'evidence': evidence,
      if (ref != null) 'ref': ref,
      if (content != null) 'content': content,
      if (retired != null) 'retired': retired,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnItemsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? topicId,
    Value<String>? type,
    Value<String>? title,
    Value<String>? url,
    Value<String>? source,
    Value<String>? licence,
    Value<int>? minutes,
    Value<bool>? required,
    Value<int>? ord,
    Value<String?>? done,
    Value<String>? stoppedAt,
    Value<String>? takeaway,
    Value<String>? evidence,
    Value<String>? ref,
    Value<String>? content,
    Value<String>? retired,
    Value<int>? rowid,
  }) {
    return LearnItemsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      topicId: topicId ?? this.topicId,
      type: type ?? this.type,
      title: title ?? this.title,
      url: url ?? this.url,
      source: source ?? this.source,
      licence: licence ?? this.licence,
      minutes: minutes ?? this.minutes,
      required: required ?? this.required,
      ord: ord ?? this.ord,
      done: done ?? this.done,
      stoppedAt: stoppedAt ?? this.stoppedAt,
      takeaway: takeaway ?? this.takeaway,
      evidence: evidence ?? this.evidence,
      ref: ref ?? this.ref,
      content: content ?? this.content,
      retired: retired ?? this.retired,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (topicId.present) {
      map['topic_id'] = Variable<String>(topicId.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (licence.present) {
      map['licence'] = Variable<String>(licence.value);
    }
    if (minutes.present) {
      map['minutes'] = Variable<int>(minutes.value);
    }
    if (required.present) {
      map['required'] = Variable<bool>(required.value);
    }
    if (ord.present) {
      map['ord'] = Variable<int>(ord.value);
    }
    if (done.present) {
      map['done'] = Variable<String>(done.value);
    }
    if (stoppedAt.present) {
      map['stopped_at'] = Variable<String>(stoppedAt.value);
    }
    if (takeaway.present) {
      map['takeaway'] = Variable<String>(takeaway.value);
    }
    if (evidence.present) {
      map['evidence'] = Variable<String>(evidence.value);
    }
    if (ref.present) {
      map['ref'] = Variable<String>(ref.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (retired.present) {
      map['retired'] = Variable<String>(retired.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnItemsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('topicId: $topicId, ')
          ..write('type: $type, ')
          ..write('title: $title, ')
          ..write('url: $url, ')
          ..write('source: $source, ')
          ..write('licence: $licence, ')
          ..write('minutes: $minutes, ')
          ..write('required: $required, ')
          ..write('ord: $ord, ')
          ..write('done: $done, ')
          ..write('stoppedAt: $stoppedAt, ')
          ..write('takeaway: $takeaway, ')
          ..write('evidence: $evidence, ')
          ..write('ref: $ref, ')
          ..write('content: $content, ')
          ..write('retired: $retired, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnCriteriaTable extends LearnCriteria with TableInfo<$LearnCriteriaTable, Criterion> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnCriteriaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _programIdMeta = const VerificationMeta('programId');
  @override
  late final GeneratedColumn<String> programId = GeneratedColumn<String>(
    'program_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _refMeta = const VerificationMeta('ref');
  @override
  late final GeneratedColumn<String> ref = GeneratedColumn<String>(
    'ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _essentialMeta = const VerificationMeta('essential');
  @override
  late final GeneratedColumn<bool> essential = GeneratedColumn<bool>(
    'essential',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("essential" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _shownMeta = const VerificationMeta('shown');
  @override
  late final GeneratedColumn<bool> shown = GeneratedColumn<bool>(
    'shown',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("shown" IN (0, 1))'),
  );
  static const VerificationMeta _ordMeta = const VerificationMeta('ord');
  @override
  late final GeneratedColumn<int> ord = GeneratedColumn<int>(
    'ord',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    programId,
    ref,
    body,
    essential,
    kind,
    source,
    shown,
    ord,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_criteria';
  @override
  VerificationContext validateIntegrity(Insertable<Criterion> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('program_id')) {
      context.handle(_programIdMeta, programId.isAcceptableOrUnknown(data['program_id']!, _programIdMeta));
    } else if (isInserting) {
      context.missing(_programIdMeta);
    }
    if (data.containsKey('ref')) {
      context.handle(_refMeta, ref.isAcceptableOrUnknown(data['ref']!, _refMeta));
    } else if (isInserting) {
      context.missing(_refMeta);
    }
    if (data.containsKey('body')) {
      context.handle(_bodyMeta, body.isAcceptableOrUnknown(data['body']!, _bodyMeta));
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('essential')) {
      context.handle(_essentialMeta, essential.isAcceptableOrUnknown(data['essential']!, _essentialMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    }
    if (data.containsKey('source')) {
      context.handle(_sourceMeta, source.isAcceptableOrUnknown(data['source']!, _sourceMeta));
    }
    if (data.containsKey('shown')) {
      context.handle(_shownMeta, shown.isAcceptableOrUnknown(data['shown']!, _shownMeta));
    }
    if (data.containsKey('ord')) {
      context.handle(_ordMeta, ord.isAcceptableOrUnknown(data['ord']!, _ordMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Criterion map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Criterion(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      programId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}program_id'],
      )!,
      ref: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ref'])!,
      body: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}body'])!,
      essential: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}essential'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      source: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
      shown: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}shown']),
      ord: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}ord'])!,
    );
  }

  @override
  $LearnCriteriaTable createAlias(String alias) {
    return $LearnCriteriaTable(attachedDatabase, alias);
  }
}

class Criterion extends DataClass implements Insertable<Criterion> {
  final String id;
  final String hlc;
  final bool deleted;
  final String programId;

  /// The plan's id for it ("e1"), which topics list in their criteria.
  final String ref;
  final String body;
  final bool essential;

  /// skill | requirement | value | knowledge … as the sender names it.
  final String kind;

  /// Where it comes from: "ESCO", "advert", "AI".
  final String source;

  /// Whether the learner's CV already shows it; null when not known.
  final bool? shown;
  final int ord;
  const Criterion({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.programId,
    required this.ref,
    required this.body,
    required this.essential,
    required this.kind,
    required this.source,
    this.shown,
    required this.ord,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['program_id'] = Variable<String>(programId);
    map['ref'] = Variable<String>(ref);
    map['body'] = Variable<String>(body);
    map['essential'] = Variable<bool>(essential);
    map['kind'] = Variable<String>(kind);
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || shown != null) {
      map['shown'] = Variable<bool>(shown);
    }
    map['ord'] = Variable<int>(ord);
    return map;
  }

  LearnCriteriaCompanion toCompanion(bool nullToAbsent) {
    return LearnCriteriaCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      programId: Value(programId),
      ref: Value(ref),
      body: Value(body),
      essential: Value(essential),
      kind: Value(kind),
      source: Value(source),
      shown: shown == null && nullToAbsent ? const Value.absent() : Value(shown),
      ord: Value(ord),
    );
  }

  factory Criterion.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Criterion(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      programId: serializer.fromJson<String>(json['programId']),
      ref: serializer.fromJson<String>(json['ref']),
      body: serializer.fromJson<String>(json['body']),
      essential: serializer.fromJson<bool>(json['essential']),
      kind: serializer.fromJson<String>(json['kind']),
      source: serializer.fromJson<String>(json['source']),
      shown: serializer.fromJson<bool?>(json['shown']),
      ord: serializer.fromJson<int>(json['ord']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'programId': serializer.toJson<String>(programId),
      'ref': serializer.toJson<String>(ref),
      'body': serializer.toJson<String>(body),
      'essential': serializer.toJson<bool>(essential),
      'kind': serializer.toJson<String>(kind),
      'source': serializer.toJson<String>(source),
      'shown': serializer.toJson<bool?>(shown),
      'ord': serializer.toJson<int>(ord),
    };
  }

  Criterion copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? programId,
    String? ref,
    String? body,
    bool? essential,
    String? kind,
    String? source,
    Value<bool?> shown = const Value.absent(),
    int? ord,
  }) => Criterion(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    programId: programId ?? this.programId,
    ref: ref ?? this.ref,
    body: body ?? this.body,
    essential: essential ?? this.essential,
    kind: kind ?? this.kind,
    source: source ?? this.source,
    shown: shown.present ? shown.value : this.shown,
    ord: ord ?? this.ord,
  );
  Criterion copyWithCompanion(LearnCriteriaCompanion data) {
    return Criterion(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      programId: data.programId.present ? data.programId.value : this.programId,
      ref: data.ref.present ? data.ref.value : this.ref,
      body: data.body.present ? data.body.value : this.body,
      essential: data.essential.present ? data.essential.value : this.essential,
      kind: data.kind.present ? data.kind.value : this.kind,
      source: data.source.present ? data.source.value : this.source,
      shown: data.shown.present ? data.shown.value : this.shown,
      ord: data.ord.present ? data.ord.value : this.ord,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Criterion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('ref: $ref, ')
          ..write('body: $body, ')
          ..write('essential: $essential, ')
          ..write('kind: $kind, ')
          ..write('source: $source, ')
          ..write('shown: $shown, ')
          ..write('ord: $ord')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, hlc, deleted, programId, ref, body, essential, kind, source, shown, ord);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Criterion &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.programId == this.programId &&
          other.ref == this.ref &&
          other.body == this.body &&
          other.essential == this.essential &&
          other.kind == this.kind &&
          other.source == this.source &&
          other.shown == this.shown &&
          other.ord == this.ord);
}

class LearnCriteriaCompanion extends UpdateCompanion<Criterion> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> programId;
  final Value<String> ref;
  final Value<String> body;
  final Value<bool> essential;
  final Value<String> kind;
  final Value<String> source;
  final Value<bool?> shown;
  final Value<int> ord;
  final Value<int> rowid;
  const LearnCriteriaCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    this.ref = const Value.absent(),
    this.body = const Value.absent(),
    this.essential = const Value.absent(),
    this.kind = const Value.absent(),
    this.source = const Value.absent(),
    this.shown = const Value.absent(),
    this.ord = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnCriteriaCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String programId,
    required String ref,
    required String body,
    this.essential = const Value.absent(),
    this.kind = const Value.absent(),
    this.source = const Value.absent(),
    this.shown = const Value.absent(),
    this.ord = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       programId = Value(programId),
       ref = Value(ref),
       body = Value(body);
  static Insertable<Criterion> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? programId,
    Expression<String>? ref,
    Expression<String>? body,
    Expression<bool>? essential,
    Expression<String>? kind,
    Expression<String>? source,
    Expression<bool>? shown,
    Expression<int>? ord,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (programId != null) 'program_id': programId,
      if (ref != null) 'ref': ref,
      if (body != null) 'body': body,
      if (essential != null) 'essential': essential,
      if (kind != null) 'kind': kind,
      if (source != null) 'source': source,
      if (shown != null) 'shown': shown,
      if (ord != null) 'ord': ord,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnCriteriaCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? programId,
    Value<String>? ref,
    Value<String>? body,
    Value<bool>? essential,
    Value<String>? kind,
    Value<String>? source,
    Value<bool?>? shown,
    Value<int>? ord,
    Value<int>? rowid,
  }) {
    return LearnCriteriaCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      programId: programId ?? this.programId,
      ref: ref ?? this.ref,
      body: body ?? this.body,
      essential: essential ?? this.essential,
      kind: kind ?? this.kind,
      source: source ?? this.source,
      shown: shown ?? this.shown,
      ord: ord ?? this.ord,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (programId.present) {
      map['program_id'] = Variable<String>(programId.value);
    }
    if (ref.present) {
      map['ref'] = Variable<String>(ref.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (essential.present) {
      map['essential'] = Variable<bool>(essential.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (shown.present) {
      map['shown'] = Variable<bool>(shown.value);
    }
    if (ord.present) {
      map['ord'] = Variable<int>(ord.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnCriteriaCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('ref: $ref, ')
          ..write('body: $body, ')
          ..write('essential: $essential, ')
          ..write('kind: $kind, ')
          ..write('source: $source, ')
          ..write('shown: $shown, ')
          ..write('ord: $ord, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnSessionsTable extends LearnSessions with TableInfo<$LearnSessionsTable, StudySession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _courseIdMeta = const VerificationMeta('courseId');
  @override
  late final GeneratedColumn<String> courseId = GeneratedColumn<String>(
    'course_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _topicIdMeta = const VerificationMeta('topicId');
  @override
  late final GeneratedColumn<String> topicId = GeneratedColumn<String>(
    'topic_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _minutesMeta = const VerificationMeta('minutes');
  @override
  late final GeneratedColumn<int> minutes = GeneratedColumn<int>(
    'minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, courseId, topicId, day, minutes, note];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_sessions';
  @override
  VerificationContext validateIntegrity(Insertable<StudySession> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('course_id')) {
      context.handle(_courseIdMeta, courseId.isAcceptableOrUnknown(data['course_id']!, _courseIdMeta));
    }
    if (data.containsKey('topic_id')) {
      context.handle(_topicIdMeta, topicId.isAcceptableOrUnknown(data['topic_id']!, _topicIdMeta));
    }
    if (data.containsKey('day')) {
      context.handle(_dayMeta, day.isAcceptableOrUnknown(data['day']!, _dayMeta));
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('minutes')) {
      context.handle(_minutesMeta, minutes.isAcceptableOrUnknown(data['minutes']!, _minutesMeta));
    } else if (isInserting) {
      context.missing(_minutesMeta);
    }
    if (data.containsKey('note')) {
      context.handle(_noteMeta, note.isAcceptableOrUnknown(data['note']!, _noteMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StudySession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudySession(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      courseId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}course_id']),
      topicId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}topic_id']),
      day: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}day'])!,
      minutes: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}minutes'])!,
      note: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}note'])!,
    );
  }

  @override
  $LearnSessionsTable createAlias(String alias) {
    return $LearnSessionsTable(attachedDatabase, alias);
  }
}

class StudySession extends DataClass implements Insertable<StudySession> {
  final String id;
  final String hlc;
  final bool deleted;
  final String? courseId;

  /// The topic studied, when the time was logged on a topic page.
  final String? topicId;
  final String day;
  final int minutes;
  final String note;
  const StudySession({
    required this.id,
    required this.hlc,
    required this.deleted,
    this.courseId,
    this.topicId,
    required this.day,
    required this.minutes,
    required this.note,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    if (!nullToAbsent || courseId != null) {
      map['course_id'] = Variable<String>(courseId);
    }
    if (!nullToAbsent || topicId != null) {
      map['topic_id'] = Variable<String>(topicId);
    }
    map['day'] = Variable<String>(day);
    map['minutes'] = Variable<int>(minutes);
    map['note'] = Variable<String>(note);
    return map;
  }

  LearnSessionsCompanion toCompanion(bool nullToAbsent) {
    return LearnSessionsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      courseId: courseId == null && nullToAbsent ? const Value.absent() : Value(courseId),
      topicId: topicId == null && nullToAbsent ? const Value.absent() : Value(topicId),
      day: Value(day),
      minutes: Value(minutes),
      note: Value(note),
    );
  }

  factory StudySession.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudySession(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      courseId: serializer.fromJson<String?>(json['courseId']),
      topicId: serializer.fromJson<String?>(json['topicId']),
      day: serializer.fromJson<String>(json['day']),
      minutes: serializer.fromJson<int>(json['minutes']),
      note: serializer.fromJson<String>(json['note']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'courseId': serializer.toJson<String?>(courseId),
      'topicId': serializer.toJson<String?>(topicId),
      'day': serializer.toJson<String>(day),
      'minutes': serializer.toJson<int>(minutes),
      'note': serializer.toJson<String>(note),
    };
  }

  StudySession copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    Value<String?> courseId = const Value.absent(),
    Value<String?> topicId = const Value.absent(),
    String? day,
    int? minutes,
    String? note,
  }) => StudySession(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    courseId: courseId.present ? courseId.value : this.courseId,
    topicId: topicId.present ? topicId.value : this.topicId,
    day: day ?? this.day,
    minutes: minutes ?? this.minutes,
    note: note ?? this.note,
  );
  StudySession copyWithCompanion(LearnSessionsCompanion data) {
    return StudySession(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      courseId: data.courseId.present ? data.courseId.value : this.courseId,
      topicId: data.topicId.present ? data.topicId.value : this.topicId,
      day: data.day.present ? data.day.value : this.day,
      minutes: data.minutes.present ? data.minutes.value : this.minutes,
      note: data.note.present ? data.note.value : this.note,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudySession(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('courseId: $courseId, ')
          ..write('topicId: $topicId, ')
          ..write('day: $day, ')
          ..write('minutes: $minutes, ')
          ..write('note: $note')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, courseId, topicId, day, minutes, note);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudySession &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.courseId == this.courseId &&
          other.topicId == this.topicId &&
          other.day == this.day &&
          other.minutes == this.minutes &&
          other.note == this.note);
}

class LearnSessionsCompanion extends UpdateCompanion<StudySession> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String?> courseId;
  final Value<String?> topicId;
  final Value<String> day;
  final Value<int> minutes;
  final Value<String> note;
  final Value<int> rowid;
  const LearnSessionsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.courseId = const Value.absent(),
    this.topicId = const Value.absent(),
    this.day = const Value.absent(),
    this.minutes = const Value.absent(),
    this.note = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnSessionsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.courseId = const Value.absent(),
    this.topicId = const Value.absent(),
    required String day,
    required int minutes,
    this.note = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       day = Value(day),
       minutes = Value(minutes);
  static Insertable<StudySession> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? courseId,
    Expression<String>? topicId,
    Expression<String>? day,
    Expression<int>? minutes,
    Expression<String>? note,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (courseId != null) 'course_id': courseId,
      if (topicId != null) 'topic_id': topicId,
      if (day != null) 'day': day,
      if (minutes != null) 'minutes': minutes,
      if (note != null) 'note': note,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnSessionsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String?>? courseId,
    Value<String?>? topicId,
    Value<String>? day,
    Value<int>? minutes,
    Value<String>? note,
    Value<int>? rowid,
  }) {
    return LearnSessionsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      courseId: courseId ?? this.courseId,
      topicId: topicId ?? this.topicId,
      day: day ?? this.day,
      minutes: minutes ?? this.minutes,
      note: note ?? this.note,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (courseId.present) {
      map['course_id'] = Variable<String>(courseId.value);
    }
    if (topicId.present) {
      map['topic_id'] = Variable<String>(topicId.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (minutes.present) {
      map['minutes'] = Variable<int>(minutes.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnSessionsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('courseId: $courseId, ')
          ..write('topicId: $topicId, ')
          ..write('day: $day, ')
          ..write('minutes: $minutes, ')
          ..write('note: $note, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnAssessmentsTable extends LearnAssessments with TableInfo<$LearnAssessmentsTable, Assessment> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnAssessmentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _courseIdMeta = const VerificationMeta('courseId');
  @override
  late final GeneratedColumn<String> courseId = GeneratedColumn<String>(
    'course_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _topicIdMeta = const VerificationMeta('topicId');
  @override
  late final GeneratedColumn<String> topicId = GeneratedColumn<String>(
    'topic_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scoreMeta = const VerificationMeta('score');
  @override
  late final GeneratedColumn<double> score = GeneratedColumn<double>(
    'score',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _maxMeta = const VerificationMeta('max');
  @override
  late final GeneratedColumn<double> max = GeneratedColumn<double>(
    'max',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(100),
  );
  static const VerificationMeta _itemIdMeta = const VerificationMeta('itemId');
  @override
  late final GeneratedColumn<String> itemId = GeneratedColumn<String>(
    'item_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _detailMeta = const VerificationMeta('detail');
  @override
  late final GeneratedColumn<String> detail = GeneratedColumn<String>(
    'detail',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    courseId,
    topicId,
    title,
    day,
    score,
    max,
    itemId,
    detail,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_assessments';
  @override
  VerificationContext validateIntegrity(Insertable<Assessment> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('course_id')) {
      context.handle(_courseIdMeta, courseId.isAcceptableOrUnknown(data['course_id']!, _courseIdMeta));
    }
    if (data.containsKey('topic_id')) {
      context.handle(_topicIdMeta, topicId.isAcceptableOrUnknown(data['topic_id']!, _topicIdMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('day')) {
      context.handle(_dayMeta, day.isAcceptableOrUnknown(data['day']!, _dayMeta));
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('score')) {
      context.handle(_scoreMeta, score.isAcceptableOrUnknown(data['score']!, _scoreMeta));
    } else if (isInserting) {
      context.missing(_scoreMeta);
    }
    if (data.containsKey('max')) {
      context.handle(_maxMeta, max.isAcceptableOrUnknown(data['max']!, _maxMeta));
    }
    if (data.containsKey('item_id')) {
      context.handle(_itemIdMeta, itemId.isAcceptableOrUnknown(data['item_id']!, _itemIdMeta));
    }
    if (data.containsKey('detail')) {
      context.handle(_detailMeta, detail.isAcceptableOrUnknown(data['detail']!, _detailMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Assessment map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Assessment(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      courseId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}course_id']),
      topicId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}topic_id']),
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      day: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}day'])!,
      score: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}score'])!,
      max: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}max'])!,
      itemId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}item_id']),
      detail: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}detail'])!,
    );
  }

  @override
  $LearnAssessmentsTable createAlias(String alias) {
    return $LearnAssessmentsTable(attachedDatabase, alias);
  }
}

class Assessment extends DataClass implements Insertable<Assessment> {
  final String id;
  final String hlc;
  final bool deleted;
  final String? courseId;

  /// The topic whose quiz this is, null for a test recorded by hand.
  final String? topicId;
  final String title;
  final String day;
  final double score;
  final double max;

  /// The study item this result is for (an interview drill practised on
  /// its topic), null for a quiz or a test recorded by hand.
  final String? itemId;

  /// More about the attempt, as JSON, '' for quizzes and tests. A drill
  /// attempt keeps its four self-rated checks, the seconds used, the
  /// scenario frame, the story used and a note (see interview.dart). Only
  /// rows with a detail are drill attempts.
  final String detail;
  const Assessment({
    required this.id,
    required this.hlc,
    required this.deleted,
    this.courseId,
    this.topicId,
    required this.title,
    required this.day,
    required this.score,
    required this.max,
    this.itemId,
    required this.detail,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    if (!nullToAbsent || courseId != null) {
      map['course_id'] = Variable<String>(courseId);
    }
    if (!nullToAbsent || topicId != null) {
      map['topic_id'] = Variable<String>(topicId);
    }
    map['title'] = Variable<String>(title);
    map['day'] = Variable<String>(day);
    map['score'] = Variable<double>(score);
    map['max'] = Variable<double>(max);
    if (!nullToAbsent || itemId != null) {
      map['item_id'] = Variable<String>(itemId);
    }
    map['detail'] = Variable<String>(detail);
    return map;
  }

  LearnAssessmentsCompanion toCompanion(bool nullToAbsent) {
    return LearnAssessmentsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      courseId: courseId == null && nullToAbsent ? const Value.absent() : Value(courseId),
      topicId: topicId == null && nullToAbsent ? const Value.absent() : Value(topicId),
      title: Value(title),
      day: Value(day),
      score: Value(score),
      max: Value(max),
      itemId: itemId == null && nullToAbsent ? const Value.absent() : Value(itemId),
      detail: Value(detail),
    );
  }

  factory Assessment.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Assessment(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      courseId: serializer.fromJson<String?>(json['courseId']),
      topicId: serializer.fromJson<String?>(json['topicId']),
      title: serializer.fromJson<String>(json['title']),
      day: serializer.fromJson<String>(json['day']),
      score: serializer.fromJson<double>(json['score']),
      max: serializer.fromJson<double>(json['max']),
      itemId: serializer.fromJson<String?>(json['itemId']),
      detail: serializer.fromJson<String>(json['detail']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'courseId': serializer.toJson<String?>(courseId),
      'topicId': serializer.toJson<String?>(topicId),
      'title': serializer.toJson<String>(title),
      'day': serializer.toJson<String>(day),
      'score': serializer.toJson<double>(score),
      'max': serializer.toJson<double>(max),
      'itemId': serializer.toJson<String?>(itemId),
      'detail': serializer.toJson<String>(detail),
    };
  }

  Assessment copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    Value<String?> courseId = const Value.absent(),
    Value<String?> topicId = const Value.absent(),
    String? title,
    String? day,
    double? score,
    double? max,
    Value<String?> itemId = const Value.absent(),
    String? detail,
  }) => Assessment(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    courseId: courseId.present ? courseId.value : this.courseId,
    topicId: topicId.present ? topicId.value : this.topicId,
    title: title ?? this.title,
    day: day ?? this.day,
    score: score ?? this.score,
    max: max ?? this.max,
    itemId: itemId.present ? itemId.value : this.itemId,
    detail: detail ?? this.detail,
  );
  Assessment copyWithCompanion(LearnAssessmentsCompanion data) {
    return Assessment(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      courseId: data.courseId.present ? data.courseId.value : this.courseId,
      topicId: data.topicId.present ? data.topicId.value : this.topicId,
      title: data.title.present ? data.title.value : this.title,
      day: data.day.present ? data.day.value : this.day,
      score: data.score.present ? data.score.value : this.score,
      max: data.max.present ? data.max.value : this.max,
      itemId: data.itemId.present ? data.itemId.value : this.itemId,
      detail: data.detail.present ? data.detail.value : this.detail,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Assessment(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('courseId: $courseId, ')
          ..write('topicId: $topicId, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('score: $score, ')
          ..write('max: $max, ')
          ..write('itemId: $itemId, ')
          ..write('detail: $detail')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, hlc, deleted, courseId, topicId, title, day, score, max, itemId, detail);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Assessment &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.courseId == this.courseId &&
          other.topicId == this.topicId &&
          other.title == this.title &&
          other.day == this.day &&
          other.score == this.score &&
          other.max == this.max &&
          other.itemId == this.itemId &&
          other.detail == this.detail);
}

class LearnAssessmentsCompanion extends UpdateCompanion<Assessment> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String?> courseId;
  final Value<String?> topicId;
  final Value<String> title;
  final Value<String> day;
  final Value<double> score;
  final Value<double> max;
  final Value<String?> itemId;
  final Value<String> detail;
  final Value<int> rowid;
  const LearnAssessmentsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.courseId = const Value.absent(),
    this.topicId = const Value.absent(),
    this.title = const Value.absent(),
    this.day = const Value.absent(),
    this.score = const Value.absent(),
    this.max = const Value.absent(),
    this.itemId = const Value.absent(),
    this.detail = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnAssessmentsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.courseId = const Value.absent(),
    this.topicId = const Value.absent(),
    required String title,
    required String day,
    required double score,
    this.max = const Value.absent(),
    this.itemId = const Value.absent(),
    this.detail = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       day = Value(day),
       score = Value(score);
  static Insertable<Assessment> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? courseId,
    Expression<String>? topicId,
    Expression<String>? title,
    Expression<String>? day,
    Expression<double>? score,
    Expression<double>? max,
    Expression<String>? itemId,
    Expression<String>? detail,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (courseId != null) 'course_id': courseId,
      if (topicId != null) 'topic_id': topicId,
      if (title != null) 'title': title,
      if (day != null) 'day': day,
      if (score != null) 'score': score,
      if (max != null) 'max': max,
      if (itemId != null) 'item_id': itemId,
      if (detail != null) 'detail': detail,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnAssessmentsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String?>? courseId,
    Value<String?>? topicId,
    Value<String>? title,
    Value<String>? day,
    Value<double>? score,
    Value<double>? max,
    Value<String?>? itemId,
    Value<String>? detail,
    Value<int>? rowid,
  }) {
    return LearnAssessmentsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      courseId: courseId ?? this.courseId,
      topicId: topicId ?? this.topicId,
      title: title ?? this.title,
      day: day ?? this.day,
      score: score ?? this.score,
      max: max ?? this.max,
      itemId: itemId ?? this.itemId,
      detail: detail ?? this.detail,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (courseId.present) {
      map['course_id'] = Variable<String>(courseId.value);
    }
    if (topicId.present) {
      map['topic_id'] = Variable<String>(topicId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (score.present) {
      map['score'] = Variable<double>(score.value);
    }
    if (max.present) {
      map['max'] = Variable<double>(max.value);
    }
    if (itemId.present) {
      map['item_id'] = Variable<String>(itemId.value);
    }
    if (detail.present) {
      map['detail'] = Variable<String>(detail.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnAssessmentsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('courseId: $courseId, ')
          ..write('topicId: $topicId, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('score: $score, ')
          ..write('max: $max, ')
          ..write('itemId: $itemId, ')
          ..write('detail: $detail, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnSkillsTable extends LearnSkills with TableInfo<$LearnSkillsTable, Skill> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnSkillsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta('category');
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('General'),
  );
  static const VerificationMeta _levelMeta = const VerificationMeta('level');
  @override
  late final GeneratedColumn<int> level = GeneratedColumn<int>(
    'level',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _targetMeta = const VerificationMeta('target');
  @override
  late final GeneratedColumn<int> target = GeneratedColumn<int>(
    'target',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(3),
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, name, category, level, target, updated];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_skills';
  @override
  VerificationContext validateIntegrity(Insertable<Skill> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('category')) {
      context.handle(_categoryMeta, category.isAcceptableOrUnknown(data['category']!, _categoryMeta));
    }
    if (data.containsKey('level')) {
      context.handle(_levelMeta, level.isAcceptableOrUnknown(data['level']!, _levelMeta));
    }
    if (data.containsKey('target')) {
      context.handle(_targetMeta, target.isAcceptableOrUnknown(data['target']!, _targetMeta));
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Skill map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Skill(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      category: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}category'])!,
      level: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}level'])!,
      target: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}target'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $LearnSkillsTable createAlias(String alias) {
    return $LearnSkillsTable(attachedDatabase, alias);
  }
}

class Skill extends DataClass implements Insertable<Skill> {
  final String id;
  final String hlc;
  final bool deleted;
  final String name;
  final String category;

  /// 0 (none) to 5 (expert).
  final int level;
  final int target;
  final String updated;
  const Skill({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.name,
    required this.category,
    required this.level,
    required this.target,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['name'] = Variable<String>(name);
    map['category'] = Variable<String>(category);
    map['level'] = Variable<int>(level);
    map['target'] = Variable<int>(target);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  LearnSkillsCompanion toCompanion(bool nullToAbsent) {
    return LearnSkillsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      name: Value(name),
      category: Value(category),
      level: Value(level),
      target: Value(target),
      updated: Value(updated),
    );
  }

  factory Skill.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Skill(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      name: serializer.fromJson<String>(json['name']),
      category: serializer.fromJson<String>(json['category']),
      level: serializer.fromJson<int>(json['level']),
      target: serializer.fromJson<int>(json['target']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'name': serializer.toJson<String>(name),
      'category': serializer.toJson<String>(category),
      'level': serializer.toJson<int>(level),
      'target': serializer.toJson<int>(target),
      'updated': serializer.toJson<String>(updated),
    };
  }

  Skill copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? name,
    String? category,
    int? level,
    int? target,
    String? updated,
  }) => Skill(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    name: name ?? this.name,
    category: category ?? this.category,
    level: level ?? this.level,
    target: target ?? this.target,
    updated: updated ?? this.updated,
  );
  Skill copyWithCompanion(LearnSkillsCompanion data) {
    return Skill(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      name: data.name.present ? data.name.value : this.name,
      category: data.category.present ? data.category.value : this.category,
      level: data.level.present ? data.level.value : this.level,
      target: data.target.present ? data.target.value : this.target,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Skill(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('name: $name, ')
          ..write('category: $category, ')
          ..write('level: $level, ')
          ..write('target: $target, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, name, category, level, target, updated);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Skill &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.name == this.name &&
          other.category == this.category &&
          other.level == this.level &&
          other.target == this.target &&
          other.updated == this.updated);
}

class LearnSkillsCompanion extends UpdateCompanion<Skill> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> name;
  final Value<String> category;
  final Value<int> level;
  final Value<int> target;
  final Value<String> updated;
  final Value<int> rowid;
  const LearnSkillsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.name = const Value.absent(),
    this.category = const Value.absent(),
    this.level = const Value.absent(),
    this.target = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnSkillsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String name,
    this.category = const Value.absent(),
    this.level = const Value.absent(),
    this.target = const Value.absent(),
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       updated = Value(updated);
  static Insertable<Skill> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? name,
    Expression<String>? category,
    Expression<int>? level,
    Expression<int>? target,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (name != null) 'name': name,
      if (category != null) 'category': category,
      if (level != null) 'level': level,
      if (target != null) 'target': target,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnSkillsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? name,
    Value<String>? category,
    Value<int>? level,
    Value<int>? target,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return LearnSkillsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      name: name ?? this.name,
      category: category ?? this.category,
      level: level ?? this.level,
      target: target ?? this.target,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (level.present) {
      map['level'] = Variable<int>(level.value);
    }
    if (target.present) {
      map['target'] = Variable<int>(target.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnSkillsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('name: $name, ')
          ..write('category: $category, ')
          ..write('level: $level, ')
          ..write('target: $target, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnPortfolioTable extends LearnPortfolio with TableInfo<$LearnPortfolioTable, PortfolioItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnPortfolioTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('project'),
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _skillsMeta = const VerificationMeta('skills');
  @override
  late final GeneratedColumn<String> skills = GeneratedColumn<String>(
    'skills',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta('summary');
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, title, kind, url, day, skills, summary];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_portfolio';
  @override
  VerificationContext validateIntegrity(Insertable<PortfolioItem> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    }
    if (data.containsKey('url')) {
      context.handle(_urlMeta, url.isAcceptableOrUnknown(data['url']!, _urlMeta));
    }
    if (data.containsKey('day')) {
      context.handle(_dayMeta, day.isAcceptableOrUnknown(data['day']!, _dayMeta));
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('skills')) {
      context.handle(_skillsMeta, skills.isAcceptableOrUnknown(data['skills']!, _skillsMeta));
    }
    if (data.containsKey('summary')) {
      context.handle(_summaryMeta, summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PortfolioItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PortfolioItem(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      url: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}url'])!,
      day: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}day'])!,
      skills: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}skills'])!,
      summary: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}summary'])!,
    );
  }

  @override
  $LearnPortfolioTable createAlias(String alias) {
    return $LearnPortfolioTable(attachedDatabase, alias);
  }
}

class PortfolioItem extends DataClass implements Insertable<PortfolioItem> {
  final String id;
  final String hlc;
  final bool deleted;
  final String title;

  /// project | certificate | publication | talk | contribution | degree
  final String kind;
  final String url;
  final String day;

  /// Comma-separated skill names it shows.
  final String skills;
  final String summary;
  const PortfolioItem({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.title,
    required this.kind,
    required this.url,
    required this.day,
    required this.skills,
    required this.summary,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['title'] = Variable<String>(title);
    map['kind'] = Variable<String>(kind);
    map['url'] = Variable<String>(url);
    map['day'] = Variable<String>(day);
    map['skills'] = Variable<String>(skills);
    map['summary'] = Variable<String>(summary);
    return map;
  }

  LearnPortfolioCompanion toCompanion(bool nullToAbsent) {
    return LearnPortfolioCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      title: Value(title),
      kind: Value(kind),
      url: Value(url),
      day: Value(day),
      skills: Value(skills),
      summary: Value(summary),
    );
  }

  factory PortfolioItem.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PortfolioItem(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      title: serializer.fromJson<String>(json['title']),
      kind: serializer.fromJson<String>(json['kind']),
      url: serializer.fromJson<String>(json['url']),
      day: serializer.fromJson<String>(json['day']),
      skills: serializer.fromJson<String>(json['skills']),
      summary: serializer.fromJson<String>(json['summary']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'title': serializer.toJson<String>(title),
      'kind': serializer.toJson<String>(kind),
      'url': serializer.toJson<String>(url),
      'day': serializer.toJson<String>(day),
      'skills': serializer.toJson<String>(skills),
      'summary': serializer.toJson<String>(summary),
    };
  }

  PortfolioItem copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? title,
    String? kind,
    String? url,
    String? day,
    String? skills,
    String? summary,
  }) => PortfolioItem(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    url: url ?? this.url,
    day: day ?? this.day,
    skills: skills ?? this.skills,
    summary: summary ?? this.summary,
  );
  PortfolioItem copyWithCompanion(LearnPortfolioCompanion data) {
    return PortfolioItem(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      title: data.title.present ? data.title.value : this.title,
      kind: data.kind.present ? data.kind.value : this.kind,
      url: data.url.present ? data.url.value : this.url,
      day: data.day.present ? data.day.value : this.day,
      skills: data.skills.present ? data.skills.value : this.skills,
      summary: data.summary.present ? data.summary.value : this.summary,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PortfolioItem(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('kind: $kind, ')
          ..write('url: $url, ')
          ..write('day: $day, ')
          ..write('skills: $skills, ')
          ..write('summary: $summary')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, title, kind, url, day, skills, summary);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PortfolioItem &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.title == this.title &&
          other.kind == this.kind &&
          other.url == this.url &&
          other.day == this.day &&
          other.skills == this.skills &&
          other.summary == this.summary);
}

class LearnPortfolioCompanion extends UpdateCompanion<PortfolioItem> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> title;
  final Value<String> kind;
  final Value<String> url;
  final Value<String> day;
  final Value<String> skills;
  final Value<String> summary;
  final Value<int> rowid;
  const LearnPortfolioCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.title = const Value.absent(),
    this.kind = const Value.absent(),
    this.url = const Value.absent(),
    this.day = const Value.absent(),
    this.skills = const Value.absent(),
    this.summary = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnPortfolioCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String title,
    this.kind = const Value.absent(),
    this.url = const Value.absent(),
    required String day,
    this.skills = const Value.absent(),
    this.summary = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       day = Value(day);
  static Insertable<PortfolioItem> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? title,
    Expression<String>? kind,
    Expression<String>? url,
    Expression<String>? day,
    Expression<String>? skills,
    Expression<String>? summary,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (title != null) 'title': title,
      if (kind != null) 'kind': kind,
      if (url != null) 'url': url,
      if (day != null) 'day': day,
      if (skills != null) 'skills': skills,
      if (summary != null) 'summary': summary,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnPortfolioCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? title,
    Value<String>? kind,
    Value<String>? url,
    Value<String>? day,
    Value<String>? skills,
    Value<String>? summary,
    Value<int>? rowid,
  }) {
    return LearnPortfolioCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      title: title ?? this.title,
      kind: kind ?? this.kind,
      url: url ?? this.url,
      day: day ?? this.day,
      skills: skills ?? this.skills,
      summary: summary ?? this.summary,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (skills.present) {
      map['skills'] = Variable<String>(skills.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnPortfolioCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('kind: $kind, ')
          ..write('url: $url, ')
          ..write('day: $day, ')
          ..write('skills: $skills, ')
          ..write('summary: $summary, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnNotesTable extends LearnNotes with TableInfo<$LearnNotesTable, Note> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnNotesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdMeta = const VerificationMeta('created');
  @override
  late final GeneratedColumn<String> created = GeneratedColumn<String>(
    'created',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, title, body, tags, created, updated];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_notes';
  @override
  VerificationContext validateIntegrity(Insertable<Note> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body')) {
      context.handle(_bodyMeta, body.isAcceptableOrUnknown(data['body']!, _bodyMeta));
    }
    if (data.containsKey('tags')) {
      context.handle(_tagsMeta, tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta));
    }
    if (data.containsKey('created')) {
      context.handle(_createdMeta, created.isAcceptableOrUnknown(data['created']!, _createdMeta));
    } else if (isInserting) {
      context.missing(_createdMeta);
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Note map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Note(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      body: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}body'])!,
      tags: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}tags'])!,
      created: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}created'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $LearnNotesTable createAlias(String alias) {
    return $LearnNotesTable(attachedDatabase, alias);
  }
}

class Note extends DataClass implements Insertable<Note> {
  final String id;
  final String hlc;
  final bool deleted;
  final String title;
  final String body;

  /// Comma-separated.
  final String tags;
  final String created;
  final String updated;
  const Note({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.title,
    required this.body,
    required this.tags,
    required this.created,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['title'] = Variable<String>(title);
    map['body'] = Variable<String>(body);
    map['tags'] = Variable<String>(tags);
    map['created'] = Variable<String>(created);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  LearnNotesCompanion toCompanion(bool nullToAbsent) {
    return LearnNotesCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      title: Value(title),
      body: Value(body),
      tags: Value(tags),
      created: Value(created),
      updated: Value(updated),
    );
  }

  factory Note.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Note(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      title: serializer.fromJson<String>(json['title']),
      body: serializer.fromJson<String>(json['body']),
      tags: serializer.fromJson<String>(json['tags']),
      created: serializer.fromJson<String>(json['created']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'title': serializer.toJson<String>(title),
      'body': serializer.toJson<String>(body),
      'tags': serializer.toJson<String>(tags),
      'created': serializer.toJson<String>(created),
      'updated': serializer.toJson<String>(updated),
    };
  }

  Note copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? title,
    String? body,
    String? tags,
    String? created,
    String? updated,
  }) => Note(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    title: title ?? this.title,
    body: body ?? this.body,
    tags: tags ?? this.tags,
    created: created ?? this.created,
    updated: updated ?? this.updated,
  );
  Note copyWithCompanion(LearnNotesCompanion data) {
    return Note(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      title: data.title.present ? data.title.value : this.title,
      body: data.body.present ? data.body.value : this.body,
      tags: data.tags.present ? data.tags.value : this.tags,
      created: data.created.present ? data.created.value : this.created,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Note(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('tags: $tags, ')
          ..write('created: $created, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, title, body, tags, created, updated);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Note &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.title == this.title &&
          other.body == this.body &&
          other.tags == this.tags &&
          other.created == this.created &&
          other.updated == this.updated);
}

class LearnNotesCompanion extends UpdateCompanion<Note> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> title;
  final Value<String> body;
  final Value<String> tags;
  final Value<String> created;
  final Value<String> updated;
  final Value<int> rowid;
  const LearnNotesCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.title = const Value.absent(),
    this.body = const Value.absent(),
    this.tags = const Value.absent(),
    this.created = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnNotesCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String title,
    this.body = const Value.absent(),
    this.tags = const Value.absent(),
    required String created,
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       created = Value(created),
       updated = Value(updated);
  static Insertable<Note> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? title,
    Expression<String>? body,
    Expression<String>? tags,
    Expression<String>? created,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (title != null) 'title': title,
      if (body != null) 'body': body,
      if (tags != null) 'tags': tags,
      if (created != null) 'created': created,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnNotesCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? title,
    Value<String>? body,
    Value<String>? tags,
    Value<String>? created,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return LearnNotesCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      title: title ?? this.title,
      body: body ?? this.body,
      tags: tags ?? this.tags,
      created: created ?? this.created,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (created.present) {
      map['created'] = Variable<String>(created.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnNotesCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('tags: $tags, ')
          ..write('created: $created, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnStoriesTable extends LearnStories with TableInfo<$LearnStoriesTable, StoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnStoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _situationMeta = const VerificationMeta('situation');
  @override
  late final GeneratedColumn<String> situation = GeneratedColumn<String>(
    'situation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _taskMeta = const VerificationMeta('task');
  @override
  late final GeneratedColumn<String> task = GeneratedColumn<String>(
    'task',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _actionMeta = const VerificationMeta('action');
  @override
  late final GeneratedColumn<String> action = GeneratedColumn<String>(
    'action',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _resultMeta = const VerificationMeta('result');
  @override
  late final GeneratedColumn<String> result = GeneratedColumn<String>(
    'result',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _criteriaMeta = const VerificationMeta('criteria');
  @override
  late final GeneratedColumn<String> criteria = GeneratedColumn<String>(
    'criteria',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _drillsMeta = const VerificationMeta('drills');
  @override
  late final GeneratedColumn<String> drills = GeneratedColumn<String>(
    'drills',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _refMeta = const VerificationMeta('ref');
  @override
  late final GeneratedColumn<String> ref = GeneratedColumn<String>(
    'ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdMeta = const VerificationMeta('created');
  @override
  late final GeneratedColumn<String> created = GeneratedColumn<String>(
    'created',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    title,
    situation,
    task,
    action,
    result,
    criteria,
    drills,
    ref,
    created,
    updated,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_stories';
  @override
  VerificationContext validateIntegrity(Insertable<StoryRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('situation')) {
      context.handle(_situationMeta, situation.isAcceptableOrUnknown(data['situation']!, _situationMeta));
    }
    if (data.containsKey('task')) {
      context.handle(_taskMeta, task.isAcceptableOrUnknown(data['task']!, _taskMeta));
    }
    if (data.containsKey('action')) {
      context.handle(_actionMeta, action.isAcceptableOrUnknown(data['action']!, _actionMeta));
    }
    if (data.containsKey('result')) {
      context.handle(_resultMeta, result.isAcceptableOrUnknown(data['result']!, _resultMeta));
    }
    if (data.containsKey('criteria')) {
      context.handle(_criteriaMeta, criteria.isAcceptableOrUnknown(data['criteria']!, _criteriaMeta));
    }
    if (data.containsKey('drills')) {
      context.handle(_drillsMeta, drills.isAcceptableOrUnknown(data['drills']!, _drillsMeta));
    }
    if (data.containsKey('ref')) {
      context.handle(_refMeta, ref.isAcceptableOrUnknown(data['ref']!, _refMeta));
    }
    if (data.containsKey('created')) {
      context.handle(_createdMeta, created.isAcceptableOrUnknown(data['created']!, _createdMeta));
    } else if (isInserting) {
      context.missing(_createdMeta);
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      situation: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}situation'])!,
      task: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}task'])!,
      action: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}action'])!,
      result: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}result'])!,
      criteria: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}criteria'])!,
      drills: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}drills'])!,
      ref: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ref'])!,
      created: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}created'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $LearnStoriesTable createAlias(String alias) {
    return $LearnStoriesTable(attachedDatabase, alias);
  }
}

class StoryRow extends DataClass implements Insertable<StoryRow> {
  final String id;
  final String hlc;
  final bool deleted;
  final String title;
  final String situation;
  final String task;
  final String action;
  final String result;

  /// Comma-separated row ids of the criteria ([LearnCriteria]) it shows.
  final String criteria;

  /// Comma-separated row ids of the interview drills ([LearnItems]) it
  /// answers.
  final String drills;

  /// The Udyoga story card it links (`udyoga.story.<id>`), '' for the
  /// learner's own story.
  final String ref;
  final String created;
  final String updated;
  const StoryRow({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.title,
    required this.situation,
    required this.task,
    required this.action,
    required this.result,
    required this.criteria,
    required this.drills,
    required this.ref,
    required this.created,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['title'] = Variable<String>(title);
    map['situation'] = Variable<String>(situation);
    map['task'] = Variable<String>(task);
    map['action'] = Variable<String>(action);
    map['result'] = Variable<String>(result);
    map['criteria'] = Variable<String>(criteria);
    map['drills'] = Variable<String>(drills);
    map['ref'] = Variable<String>(ref);
    map['created'] = Variable<String>(created);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  LearnStoriesCompanion toCompanion(bool nullToAbsent) {
    return LearnStoriesCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      title: Value(title),
      situation: Value(situation),
      task: Value(task),
      action: Value(action),
      result: Value(result),
      criteria: Value(criteria),
      drills: Value(drills),
      ref: Value(ref),
      created: Value(created),
      updated: Value(updated),
    );
  }

  factory StoryRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryRow(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      title: serializer.fromJson<String>(json['title']),
      situation: serializer.fromJson<String>(json['situation']),
      task: serializer.fromJson<String>(json['task']),
      action: serializer.fromJson<String>(json['action']),
      result: serializer.fromJson<String>(json['result']),
      criteria: serializer.fromJson<String>(json['criteria']),
      drills: serializer.fromJson<String>(json['drills']),
      ref: serializer.fromJson<String>(json['ref']),
      created: serializer.fromJson<String>(json['created']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'title': serializer.toJson<String>(title),
      'situation': serializer.toJson<String>(situation),
      'task': serializer.toJson<String>(task),
      'action': serializer.toJson<String>(action),
      'result': serializer.toJson<String>(result),
      'criteria': serializer.toJson<String>(criteria),
      'drills': serializer.toJson<String>(drills),
      'ref': serializer.toJson<String>(ref),
      'created': serializer.toJson<String>(created),
      'updated': serializer.toJson<String>(updated),
    };
  }

  StoryRow copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? title,
    String? situation,
    String? task,
    String? action,
    String? result,
    String? criteria,
    String? drills,
    String? ref,
    String? created,
    String? updated,
  }) => StoryRow(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    title: title ?? this.title,
    situation: situation ?? this.situation,
    task: task ?? this.task,
    action: action ?? this.action,
    result: result ?? this.result,
    criteria: criteria ?? this.criteria,
    drills: drills ?? this.drills,
    ref: ref ?? this.ref,
    created: created ?? this.created,
    updated: updated ?? this.updated,
  );
  StoryRow copyWithCompanion(LearnStoriesCompanion data) {
    return StoryRow(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      title: data.title.present ? data.title.value : this.title,
      situation: data.situation.present ? data.situation.value : this.situation,
      task: data.task.present ? data.task.value : this.task,
      action: data.action.present ? data.action.value : this.action,
      result: data.result.present ? data.result.value : this.result,
      criteria: data.criteria.present ? data.criteria.value : this.criteria,
      drills: data.drills.present ? data.drills.value : this.drills,
      ref: data.ref.present ? data.ref.value : this.ref,
      created: data.created.present ? data.created.value : this.created,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryRow(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('situation: $situation, ')
          ..write('task: $task, ')
          ..write('action: $action, ')
          ..write('result: $result, ')
          ..write('criteria: $criteria, ')
          ..write('drills: $drills, ')
          ..write('ref: $ref, ')
          ..write('created: $created, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    hlc,
    deleted,
    title,
    situation,
    task,
    action,
    result,
    criteria,
    drills,
    ref,
    created,
    updated,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryRow &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.title == this.title &&
          other.situation == this.situation &&
          other.task == this.task &&
          other.action == this.action &&
          other.result == this.result &&
          other.criteria == this.criteria &&
          other.drills == this.drills &&
          other.ref == this.ref &&
          other.created == this.created &&
          other.updated == this.updated);
}

class LearnStoriesCompanion extends UpdateCompanion<StoryRow> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> title;
  final Value<String> situation;
  final Value<String> task;
  final Value<String> action;
  final Value<String> result;
  final Value<String> criteria;
  final Value<String> drills;
  final Value<String> ref;
  final Value<String> created;
  final Value<String> updated;
  final Value<int> rowid;
  const LearnStoriesCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.title = const Value.absent(),
    this.situation = const Value.absent(),
    this.task = const Value.absent(),
    this.action = const Value.absent(),
    this.result = const Value.absent(),
    this.criteria = const Value.absent(),
    this.drills = const Value.absent(),
    this.ref = const Value.absent(),
    this.created = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnStoriesCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String title,
    this.situation = const Value.absent(),
    this.task = const Value.absent(),
    this.action = const Value.absent(),
    this.result = const Value.absent(),
    this.criteria = const Value.absent(),
    this.drills = const Value.absent(),
    this.ref = const Value.absent(),
    required String created,
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       created = Value(created),
       updated = Value(updated);
  static Insertable<StoryRow> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? title,
    Expression<String>? situation,
    Expression<String>? task,
    Expression<String>? action,
    Expression<String>? result,
    Expression<String>? criteria,
    Expression<String>? drills,
    Expression<String>? ref,
    Expression<String>? created,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (title != null) 'title': title,
      if (situation != null) 'situation': situation,
      if (task != null) 'task': task,
      if (action != null) 'action': action,
      if (result != null) 'result': result,
      if (criteria != null) 'criteria': criteria,
      if (drills != null) 'drills': drills,
      if (ref != null) 'ref': ref,
      if (created != null) 'created': created,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnStoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? title,
    Value<String>? situation,
    Value<String>? task,
    Value<String>? action,
    Value<String>? result,
    Value<String>? criteria,
    Value<String>? drills,
    Value<String>? ref,
    Value<String>? created,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return LearnStoriesCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      title: title ?? this.title,
      situation: situation ?? this.situation,
      task: task ?? this.task,
      action: action ?? this.action,
      result: result ?? this.result,
      criteria: criteria ?? this.criteria,
      drills: drills ?? this.drills,
      ref: ref ?? this.ref,
      created: created ?? this.created,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (situation.present) {
      map['situation'] = Variable<String>(situation.value);
    }
    if (task.present) {
      map['task'] = Variable<String>(task.value);
    }
    if (action.present) {
      map['action'] = Variable<String>(action.value);
    }
    if (result.present) {
      map['result'] = Variable<String>(result.value);
    }
    if (criteria.present) {
      map['criteria'] = Variable<String>(criteria.value);
    }
    if (drills.present) {
      map['drills'] = Variable<String>(drills.value);
    }
    if (ref.present) {
      map['ref'] = Variable<String>(ref.value);
    }
    if (created.present) {
      map['created'] = Variable<String>(created.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnStoriesCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('title: $title, ')
          ..write('situation: $situation, ')
          ..write('task: $task, ')
          ..write('action: $action, ')
          ..write('result: $result, ')
          ..write('criteria: $criteria, ')
          ..write('drills: $drills, ')
          ..write('ref: $ref, ')
          ..write('created: $created, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnRoundsTable extends LearnRounds with TableInfo<$LearnRoundsTable, RoundRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnRoundsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _programIdMeta = const VerificationMeta('programId');
  @override
  late final GeneratedColumn<String> programId = GeneratedColumn<String>(
    'program_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _frameworkMeta = const VerificationMeta('framework');
  @override
  late final GeneratedColumn<String> framework = GeneratedColumn<String>(
    'framework',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('private'),
  );
  static const VerificationMeta _settingsMeta = const VerificationMeta('settings');
  @override
  late final GeneratedColumn<String> settings = GeneratedColumn<String>(
    'settings',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _questionsMeta = const VerificationMeta('questions');
  @override
  late final GeneratedColumn<String> questions = GeneratedColumn<String>(
    'questions',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _answersMeta = const VerificationMeta('answers');
  @override
  late final GeneratedColumn<String> answers = GeneratedColumn<String>(
    'answers',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _scoringMeta = const VerificationMeta('scoring');
  @override
  late final GeneratedColumn<String> scoring = GeneratedColumn<String>(
    'scoring',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _finishedMeta = const VerificationMeta('finished');
  @override
  late final GeneratedColumn<String> finished = GeneratedColumn<String>(
    'finished',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    programId,
    title,
    day,
    framework,
    settings,
    questions,
    answers,
    scoring,
    finished,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_rounds';
  @override
  VerificationContext validateIntegrity(Insertable<RoundRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('program_id')) {
      context.handle(_programIdMeta, programId.isAcceptableOrUnknown(data['program_id']!, _programIdMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('day')) {
      context.handle(_dayMeta, day.isAcceptableOrUnknown(data['day']!, _dayMeta));
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('framework')) {
      context.handle(_frameworkMeta, framework.isAcceptableOrUnknown(data['framework']!, _frameworkMeta));
    }
    if (data.containsKey('settings')) {
      context.handle(_settingsMeta, settings.isAcceptableOrUnknown(data['settings']!, _settingsMeta));
    }
    if (data.containsKey('questions')) {
      context.handle(_questionsMeta, questions.isAcceptableOrUnknown(data['questions']!, _questionsMeta));
    } else if (isInserting) {
      context.missing(_questionsMeta);
    }
    if (data.containsKey('answers')) {
      context.handle(_answersMeta, answers.isAcceptableOrUnknown(data['answers']!, _answersMeta));
    }
    if (data.containsKey('scoring')) {
      context.handle(_scoringMeta, scoring.isAcceptableOrUnknown(data['scoring']!, _scoringMeta));
    }
    if (data.containsKey('finished')) {
      context.handle(_finishedMeta, finished.isAcceptableOrUnknown(data['finished']!, _finishedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RoundRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RoundRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      programId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}program_id']),
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      day: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}day'])!,
      framework: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}framework'])!,
      settings: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}settings'])!,
      questions: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}questions'])!,
      answers: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}answers'])!,
      scoring: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}scoring'])!,
      finished: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}finished']),
    );
  }

  @override
  $LearnRoundsTable createAlias(String alias) {
    return $LearnRoundsTable(attachedDatabase, alias);
  }
}

class RoundRow extends DataClass implements Insertable<RoundRow> {
  final String id;
  final String hlc;
  final bool deleted;
  final String? programId;
  final String title;
  final String day;

  /// A framework id from the interview engine (`nhs_values`, `private` …).
  final String framework;

  /// The panel, level and silence settings it ran with, as JSON.
  final String settings;

  /// The questions, as JSON: each drill's question, its item id and the
  /// criterion row ids it tests.
  final String questions;

  /// The saved text of each answer by question number, follow-ups
  /// included and labelled, as JSON.
  final String answers;

  /// The AI's two scoring runs and the engine version that checked them,
  /// as JSON; '' when it was not scored by an AI.
  final String scoring;

  /// When the round finished (an ISO time), null while it runs.
  final String? finished;
  const RoundRow({
    required this.id,
    required this.hlc,
    required this.deleted,
    this.programId,
    required this.title,
    required this.day,
    required this.framework,
    required this.settings,
    required this.questions,
    required this.answers,
    required this.scoring,
    this.finished,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    if (!nullToAbsent || programId != null) {
      map['program_id'] = Variable<String>(programId);
    }
    map['title'] = Variable<String>(title);
    map['day'] = Variable<String>(day);
    map['framework'] = Variable<String>(framework);
    map['settings'] = Variable<String>(settings);
    map['questions'] = Variable<String>(questions);
    map['answers'] = Variable<String>(answers);
    map['scoring'] = Variable<String>(scoring);
    if (!nullToAbsent || finished != null) {
      map['finished'] = Variable<String>(finished);
    }
    return map;
  }

  LearnRoundsCompanion toCompanion(bool nullToAbsent) {
    return LearnRoundsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      programId: programId == null && nullToAbsent ? const Value.absent() : Value(programId),
      title: Value(title),
      day: Value(day),
      framework: Value(framework),
      settings: Value(settings),
      questions: Value(questions),
      answers: Value(answers),
      scoring: Value(scoring),
      finished: finished == null && nullToAbsent ? const Value.absent() : Value(finished),
    );
  }

  factory RoundRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RoundRow(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      programId: serializer.fromJson<String?>(json['programId']),
      title: serializer.fromJson<String>(json['title']),
      day: serializer.fromJson<String>(json['day']),
      framework: serializer.fromJson<String>(json['framework']),
      settings: serializer.fromJson<String>(json['settings']),
      questions: serializer.fromJson<String>(json['questions']),
      answers: serializer.fromJson<String>(json['answers']),
      scoring: serializer.fromJson<String>(json['scoring']),
      finished: serializer.fromJson<String?>(json['finished']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'programId': serializer.toJson<String?>(programId),
      'title': serializer.toJson<String>(title),
      'day': serializer.toJson<String>(day),
      'framework': serializer.toJson<String>(framework),
      'settings': serializer.toJson<String>(settings),
      'questions': serializer.toJson<String>(questions),
      'answers': serializer.toJson<String>(answers),
      'scoring': serializer.toJson<String>(scoring),
      'finished': serializer.toJson<String?>(finished),
    };
  }

  RoundRow copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    Value<String?> programId = const Value.absent(),
    String? title,
    String? day,
    String? framework,
    String? settings,
    String? questions,
    String? answers,
    String? scoring,
    Value<String?> finished = const Value.absent(),
  }) => RoundRow(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    programId: programId.present ? programId.value : this.programId,
    title: title ?? this.title,
    day: day ?? this.day,
    framework: framework ?? this.framework,
    settings: settings ?? this.settings,
    questions: questions ?? this.questions,
    answers: answers ?? this.answers,
    scoring: scoring ?? this.scoring,
    finished: finished.present ? finished.value : this.finished,
  );
  RoundRow copyWithCompanion(LearnRoundsCompanion data) {
    return RoundRow(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      programId: data.programId.present ? data.programId.value : this.programId,
      title: data.title.present ? data.title.value : this.title,
      day: data.day.present ? data.day.value : this.day,
      framework: data.framework.present ? data.framework.value : this.framework,
      settings: data.settings.present ? data.settings.value : this.settings,
      questions: data.questions.present ? data.questions.value : this.questions,
      answers: data.answers.present ? data.answers.value : this.answers,
      scoring: data.scoring.present ? data.scoring.value : this.scoring,
      finished: data.finished.present ? data.finished.value : this.finished,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RoundRow(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('framework: $framework, ')
          ..write('settings: $settings, ')
          ..write('questions: $questions, ')
          ..write('answers: $answers, ')
          ..write('scoring: $scoring, ')
          ..write('finished: $finished')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    hlc,
    deleted,
    programId,
    title,
    day,
    framework,
    settings,
    questions,
    answers,
    scoring,
    finished,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RoundRow &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.programId == this.programId &&
          other.title == this.title &&
          other.day == this.day &&
          other.framework == this.framework &&
          other.settings == this.settings &&
          other.questions == this.questions &&
          other.answers == this.answers &&
          other.scoring == this.scoring &&
          other.finished == this.finished);
}

class LearnRoundsCompanion extends UpdateCompanion<RoundRow> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String?> programId;
  final Value<String> title;
  final Value<String> day;
  final Value<String> framework;
  final Value<String> settings;
  final Value<String> questions;
  final Value<String> answers;
  final Value<String> scoring;
  final Value<String?> finished;
  final Value<int> rowid;
  const LearnRoundsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    this.title = const Value.absent(),
    this.day = const Value.absent(),
    this.framework = const Value.absent(),
    this.settings = const Value.absent(),
    this.questions = const Value.absent(),
    this.answers = const Value.absent(),
    this.scoring = const Value.absent(),
    this.finished = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnRoundsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    required String title,
    required String day,
    this.framework = const Value.absent(),
    this.settings = const Value.absent(),
    required String questions,
    this.answers = const Value.absent(),
    this.scoring = const Value.absent(),
    this.finished = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       day = Value(day),
       questions = Value(questions);
  static Insertable<RoundRow> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? programId,
    Expression<String>? title,
    Expression<String>? day,
    Expression<String>? framework,
    Expression<String>? settings,
    Expression<String>? questions,
    Expression<String>? answers,
    Expression<String>? scoring,
    Expression<String>? finished,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (programId != null) 'program_id': programId,
      if (title != null) 'title': title,
      if (day != null) 'day': day,
      if (framework != null) 'framework': framework,
      if (settings != null) 'settings': settings,
      if (questions != null) 'questions': questions,
      if (answers != null) 'answers': answers,
      if (scoring != null) 'scoring': scoring,
      if (finished != null) 'finished': finished,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnRoundsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String?>? programId,
    Value<String>? title,
    Value<String>? day,
    Value<String>? framework,
    Value<String>? settings,
    Value<String>? questions,
    Value<String>? answers,
    Value<String>? scoring,
    Value<String?>? finished,
    Value<int>? rowid,
  }) {
    return LearnRoundsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      programId: programId ?? this.programId,
      title: title ?? this.title,
      day: day ?? this.day,
      framework: framework ?? this.framework,
      settings: settings ?? this.settings,
      questions: questions ?? this.questions,
      answers: answers ?? this.answers,
      scoring: scoring ?? this.scoring,
      finished: finished ?? this.finished,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (programId.present) {
      map['program_id'] = Variable<String>(programId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (framework.present) {
      map['framework'] = Variable<String>(framework.value);
    }
    if (settings.present) {
      map['settings'] = Variable<String>(settings.value);
    }
    if (questions.present) {
      map['questions'] = Variable<String>(questions.value);
    }
    if (answers.present) {
      map['answers'] = Variable<String>(answers.value);
    }
    if (scoring.present) {
      map['scoring'] = Variable<String>(scoring.value);
    }
    if (finished.present) {
      map['finished'] = Variable<String>(finished.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnRoundsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('title: $title, ')
          ..write('day: $day, ')
          ..write('framework: $framework, ')
          ..write('settings: $settings, ')
          ..write('questions: $questions, ')
          ..write('answers: $answers, ')
          ..write('scoring: $scoring, ')
          ..write('finished: $finished, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnJourneysTable extends LearnJourneys with TableInfo<$LearnJourneysTable, JourneyRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnJourneysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _programIdMeta = const VerificationMeta('programId');
  @override
  late final GeneratedColumn<String> programId = GeneratedColumn<String>(
    'program_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _journeyMeta = const VerificationMeta('journey');
  @override
  late final GeneratedColumn<String> journey = GeneratedColumn<String>(
    'journey',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stageMeta = const VerificationMeta('stage');
  @override
  late final GeneratedColumn<String> stage = GeneratedColumn<String>(
    'stage',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _progressMeta = const VerificationMeta('progress');
  @override
  late final GeneratedColumn<String> progress = GeneratedColumn<String>(
    'progress',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, programId, journey, stage, progress, updated];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_journeys';
  @override
  VerificationContext validateIntegrity(Insertable<JourneyRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('program_id')) {
      context.handle(_programIdMeta, programId.isAcceptableOrUnknown(data['program_id']!, _programIdMeta));
    } else if (isInserting) {
      context.missing(_programIdMeta);
    }
    if (data.containsKey('journey')) {
      context.handle(_journeyMeta, journey.isAcceptableOrUnknown(data['journey']!, _journeyMeta));
    } else if (isInserting) {
      context.missing(_journeyMeta);
    }
    if (data.containsKey('stage')) {
      context.handle(_stageMeta, stage.isAcceptableOrUnknown(data['stage']!, _stageMeta));
    }
    if (data.containsKey('progress')) {
      context.handle(_progressMeta, progress.isAcceptableOrUnknown(data['progress']!, _progressMeta));
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  JourneyRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return JourneyRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      programId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}program_id'],
      )!,
      journey: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}journey'])!,
      stage: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}stage'])!,
      progress: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}progress'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $LearnJourneysTable createAlias(String alias) {
    return $LearnJourneysTable(attachedDatabase, alias);
  }
}

class JourneyRow extends DataClass implements Insertable<JourneyRow> {
  final String id;
  final String hlc;
  final bool deleted;
  final String programId;

  /// The journey as sent, as JSON.
  final String journey;

  /// The stage the learner is on (a `journeyStages` id), '' before they
  /// pick one.
  final String stage;

  /// What the learner did, as JSON: per stage, the artefacts ticked or
  /// noted, the checklist items ticked, the last check result and a pasted
  /// draft (see journey_book.dart).
  final String progress;
  final String updated;
  const JourneyRow({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.programId,
    required this.journey,
    required this.stage,
    required this.progress,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['program_id'] = Variable<String>(programId);
    map['journey'] = Variable<String>(journey);
    map['stage'] = Variable<String>(stage);
    map['progress'] = Variable<String>(progress);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  LearnJourneysCompanion toCompanion(bool nullToAbsent) {
    return LearnJourneysCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      programId: Value(programId),
      journey: Value(journey),
      stage: Value(stage),
      progress: Value(progress),
      updated: Value(updated),
    );
  }

  factory JourneyRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return JourneyRow(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      programId: serializer.fromJson<String>(json['programId']),
      journey: serializer.fromJson<String>(json['journey']),
      stage: serializer.fromJson<String>(json['stage']),
      progress: serializer.fromJson<String>(json['progress']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'programId': serializer.toJson<String>(programId),
      'journey': serializer.toJson<String>(journey),
      'stage': serializer.toJson<String>(stage),
      'progress': serializer.toJson<String>(progress),
      'updated': serializer.toJson<String>(updated),
    };
  }

  JourneyRow copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? programId,
    String? journey,
    String? stage,
    String? progress,
    String? updated,
  }) => JourneyRow(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    programId: programId ?? this.programId,
    journey: journey ?? this.journey,
    stage: stage ?? this.stage,
    progress: progress ?? this.progress,
    updated: updated ?? this.updated,
  );
  JourneyRow copyWithCompanion(LearnJourneysCompanion data) {
    return JourneyRow(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      programId: data.programId.present ? data.programId.value : this.programId,
      journey: data.journey.present ? data.journey.value : this.journey,
      stage: data.stage.present ? data.stage.value : this.stage,
      progress: data.progress.present ? data.progress.value : this.progress,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('JourneyRow(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('journey: $journey, ')
          ..write('stage: $stage, ')
          ..write('progress: $progress, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, programId, journey, stage, progress, updated);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is JourneyRow &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.programId == this.programId &&
          other.journey == this.journey &&
          other.stage == this.stage &&
          other.progress == this.progress &&
          other.updated == this.updated);
}

class LearnJourneysCompanion extends UpdateCompanion<JourneyRow> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> programId;
  final Value<String> journey;
  final Value<String> stage;
  final Value<String> progress;
  final Value<String> updated;
  final Value<int> rowid;
  const LearnJourneysCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    this.journey = const Value.absent(),
    this.stage = const Value.absent(),
    this.progress = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnJourneysCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String programId,
    required String journey,
    this.stage = const Value.absent(),
    this.progress = const Value.absent(),
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       programId = Value(programId),
       journey = Value(journey),
       updated = Value(updated);
  static Insertable<JourneyRow> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? programId,
    Expression<String>? journey,
    Expression<String>? stage,
    Expression<String>? progress,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (programId != null) 'program_id': programId,
      if (journey != null) 'journey': journey,
      if (stage != null) 'stage': stage,
      if (progress != null) 'progress': progress,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnJourneysCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? programId,
    Value<String>? journey,
    Value<String>? stage,
    Value<String>? progress,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return LearnJourneysCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      programId: programId ?? this.programId,
      journey: journey ?? this.journey,
      stage: stage ?? this.stage,
      progress: progress ?? this.progress,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (programId.present) {
      map['program_id'] = Variable<String>(programId.value);
    }
    if (journey.present) {
      map['journey'] = Variable<String>(journey.value);
    }
    if (stage.present) {
      map['stage'] = Variable<String>(stage.value);
    }
    if (progress.present) {
      map['progress'] = Variable<String>(progress.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnJourneysCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('journey: $journey, ')
          ..write('stage: $stage, ')
          ..write('progress: $progress, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnFactSourcesTable extends LearnFactSources with TableInfo<$LearnFactSourcesTable, FactSource> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnFactSourcesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _programIdMeta = const VerificationMeta('programId');
  @override
  late final GeneratedColumn<String> programId = GeneratedColumn<String>(
    'program_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _employerMeta = const VerificationMeta('employer');
  @override
  late final GeneratedColumn<String> employer = GeneratedColumn<String>(
    'employer',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceDateMeta = const VerificationMeta('sourceDate');
  @override
  late final GeneratedColumn<String> sourceDate = GeneratedColumn<String>(
    'source_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta('fetchedAt');
  @override
  late final GeneratedColumn<String> fetchedAt = GeneratedColumn<String>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    programId,
    employer,
    kind,
    url,
    title,
    sourceDate,
    fetchedAt,
    body,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_fact_sources';
  @override
  VerificationContext validateIntegrity(Insertable<FactSource> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('program_id')) {
      context.handle(_programIdMeta, programId.isAcceptableOrUnknown(data['program_id']!, _programIdMeta));
    } else if (isInserting) {
      context.missing(_programIdMeta);
    }
    if (data.containsKey('employer')) {
      context.handle(_employerMeta, employer.isAcceptableOrUnknown(data['employer']!, _employerMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('url')) {
      context.handle(_urlMeta, url.isAcceptableOrUnknown(data['url']!, _urlMeta));
    }
    if (data.containsKey('title')) {
      context.handle(_titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    }
    if (data.containsKey('source_date')) {
      context.handle(
        _sourceDateMeta,
        sourceDate.isAcceptableOrUnknown(data['source_date']!, _sourceDateMeta),
      );
    }
    if (data.containsKey('fetched_at')) {
      context.handle(_fetchedAtMeta, fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta));
    } else if (isInserting) {
      context.missing(_fetchedAtMeta);
    }
    if (data.containsKey('body')) {
      context.handle(_bodyMeta, body.isAcceptableOrUnknown(data['body']!, _bodyMeta));
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FactSource map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FactSource(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      programId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}program_id'],
      )!,
      employer: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}employer'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      url: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}url'])!,
      title: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      sourceDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_date'],
      )!,
      fetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fetched_at'],
      )!,
      body: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}body'])!,
    );
  }

  @override
  $LearnFactSourcesTable createAlias(String alias) {
    return $LearnFactSourcesTable(attachedDatabase, alias);
  }
}

class FactSource extends DataClass implements Insertable<FactSource> {
  final String id;
  final String hlc;
  final bool deleted;
  final String programId;
  final String employer;

  /// One of `sourceKinds` in dossier.dart.
  final String kind;
  final String url;
  final String title;

  /// The source's own date (yyyy-MM-dd): a board meeting, a survey year's
  /// publication, a report; '' when not known.
  final String sourceDate;

  /// When it was pasted or fetched (an ISO time).
  final String fetchedAt;

  /// The text itself, clipped (see `maxSourceText`).
  final String body;
  const FactSource({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.programId,
    required this.employer,
    required this.kind,
    required this.url,
    required this.title,
    required this.sourceDate,
    required this.fetchedAt,
    required this.body,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['program_id'] = Variable<String>(programId);
    map['employer'] = Variable<String>(employer);
    map['kind'] = Variable<String>(kind);
    map['url'] = Variable<String>(url);
    map['title'] = Variable<String>(title);
    map['source_date'] = Variable<String>(sourceDate);
    map['fetched_at'] = Variable<String>(fetchedAt);
    map['body'] = Variable<String>(body);
    return map;
  }

  LearnFactSourcesCompanion toCompanion(bool nullToAbsent) {
    return LearnFactSourcesCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      programId: Value(programId),
      employer: Value(employer),
      kind: Value(kind),
      url: Value(url),
      title: Value(title),
      sourceDate: Value(sourceDate),
      fetchedAt: Value(fetchedAt),
      body: Value(body),
    );
  }

  factory FactSource.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FactSource(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      programId: serializer.fromJson<String>(json['programId']),
      employer: serializer.fromJson<String>(json['employer']),
      kind: serializer.fromJson<String>(json['kind']),
      url: serializer.fromJson<String>(json['url']),
      title: serializer.fromJson<String>(json['title']),
      sourceDate: serializer.fromJson<String>(json['sourceDate']),
      fetchedAt: serializer.fromJson<String>(json['fetchedAt']),
      body: serializer.fromJson<String>(json['body']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'programId': serializer.toJson<String>(programId),
      'employer': serializer.toJson<String>(employer),
      'kind': serializer.toJson<String>(kind),
      'url': serializer.toJson<String>(url),
      'title': serializer.toJson<String>(title),
      'sourceDate': serializer.toJson<String>(sourceDate),
      'fetchedAt': serializer.toJson<String>(fetchedAt),
      'body': serializer.toJson<String>(body),
    };
  }

  FactSource copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? programId,
    String? employer,
    String? kind,
    String? url,
    String? title,
    String? sourceDate,
    String? fetchedAt,
    String? body,
  }) => FactSource(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    programId: programId ?? this.programId,
    employer: employer ?? this.employer,
    kind: kind ?? this.kind,
    url: url ?? this.url,
    title: title ?? this.title,
    sourceDate: sourceDate ?? this.sourceDate,
    fetchedAt: fetchedAt ?? this.fetchedAt,
    body: body ?? this.body,
  );
  FactSource copyWithCompanion(LearnFactSourcesCompanion data) {
    return FactSource(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      programId: data.programId.present ? data.programId.value : this.programId,
      employer: data.employer.present ? data.employer.value : this.employer,
      kind: data.kind.present ? data.kind.value : this.kind,
      url: data.url.present ? data.url.value : this.url,
      title: data.title.present ? data.title.value : this.title,
      sourceDate: data.sourceDate.present ? data.sourceDate.value : this.sourceDate,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
      body: data.body.present ? data.body.value : this.body,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FactSource(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('employer: $employer, ')
          ..write('kind: $kind, ')
          ..write('url: $url, ')
          ..write('title: $title, ')
          ..write('sourceDate: $sourceDate, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('body: $body')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, hlc, deleted, programId, employer, kind, url, title, sourceDate, fetchedAt, body);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FactSource &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.programId == this.programId &&
          other.employer == this.employer &&
          other.kind == this.kind &&
          other.url == this.url &&
          other.title == this.title &&
          other.sourceDate == this.sourceDate &&
          other.fetchedAt == this.fetchedAt &&
          other.body == this.body);
}

class LearnFactSourcesCompanion extends UpdateCompanion<FactSource> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> programId;
  final Value<String> employer;
  final Value<String> kind;
  final Value<String> url;
  final Value<String> title;
  final Value<String> sourceDate;
  final Value<String> fetchedAt;
  final Value<String> body;
  final Value<int> rowid;
  const LearnFactSourcesCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    this.employer = const Value.absent(),
    this.kind = const Value.absent(),
    this.url = const Value.absent(),
    this.title = const Value.absent(),
    this.sourceDate = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.body = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnFactSourcesCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String programId,
    this.employer = const Value.absent(),
    required String kind,
    this.url = const Value.absent(),
    this.title = const Value.absent(),
    this.sourceDate = const Value.absent(),
    required String fetchedAt,
    required String body,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       programId = Value(programId),
       kind = Value(kind),
       fetchedAt = Value(fetchedAt),
       body = Value(body);
  static Insertable<FactSource> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? programId,
    Expression<String>? employer,
    Expression<String>? kind,
    Expression<String>? url,
    Expression<String>? title,
    Expression<String>? sourceDate,
    Expression<String>? fetchedAt,
    Expression<String>? body,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (programId != null) 'program_id': programId,
      if (employer != null) 'employer': employer,
      if (kind != null) 'kind': kind,
      if (url != null) 'url': url,
      if (title != null) 'title': title,
      if (sourceDate != null) 'source_date': sourceDate,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (body != null) 'body': body,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnFactSourcesCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? programId,
    Value<String>? employer,
    Value<String>? kind,
    Value<String>? url,
    Value<String>? title,
    Value<String>? sourceDate,
    Value<String>? fetchedAt,
    Value<String>? body,
    Value<int>? rowid,
  }) {
    return LearnFactSourcesCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      programId: programId ?? this.programId,
      employer: employer ?? this.employer,
      kind: kind ?? this.kind,
      url: url ?? this.url,
      title: title ?? this.title,
      sourceDate: sourceDate ?? this.sourceDate,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      body: body ?? this.body,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (programId.present) {
      map['program_id'] = Variable<String>(programId.value);
    }
    if (employer.present) {
      map['employer'] = Variable<String>(employer.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (sourceDate.present) {
      map['source_date'] = Variable<String>(sourceDate.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<String>(fetchedAt.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnFactSourcesCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('employer: $employer, ')
          ..write('kind: $kind, ')
          ..write('url: $url, ')
          ..write('title: $title, ')
          ..write('sourceDate: $sourceDate, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('body: $body, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnFactsTable extends LearnFacts with TableInfo<$LearnFactsTable, FactCard> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnFactsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _programIdMeta = const VerificationMeta('programId');
  @override
  late final GeneratedColumn<String> programId = GeneratedColumn<String>(
    'program_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _employerMeta = const VerificationMeta('employer');
  @override
  late final GeneratedColumn<String> employer = GeneratedColumn<String>(
    'employer',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _claimMeta = const VerificationMeta('claim');
  @override
  late final GeneratedColumn<String> claim = GeneratedColumn<String>(
    'claim',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceIdMeta = const VerificationMeta('sourceId');
  @override
  late final GeneratedColumn<String> sourceId = GeneratedColumn<String>(
    'source_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceUrlMeta = const VerificationMeta('sourceUrl');
  @override
  late final GeneratedColumn<String> sourceUrl = GeneratedColumn<String>(
    'source_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceTitleMeta = const VerificationMeta('sourceTitle');
  @override
  late final GeneratedColumn<String> sourceTitle = GeneratedColumn<String>(
    'source_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sourceDateMeta = const VerificationMeta('sourceDate');
  @override
  late final GeneratedColumn<String> sourceDate = GeneratedColumn<String>(
    'source_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _fetchedAtMeta = const VerificationMeta('fetchedAt');
  @override
  late final GeneratedColumn<String> fetchedAt = GeneratedColumn<String>(
    'fetched_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _quoteMeta = const VerificationMeta('quote');
  @override
  late final GeneratedColumn<String> quote = GeneratedColumn<String>(
    'quote',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('inference'),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('other'),
  );
  static const VerificationMeta _staleAfterMeta = const VerificationMeta('staleAfter');
  @override
  late final GeneratedColumn<String> staleAfter = GeneratedColumn<String>(
    'stale_after',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _originMeta = const VerificationMeta('origin');
  @override
  late final GeneratedColumn<String> origin = GeneratedColumn<String>(
    'origin',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('you'),
  );
  static const VerificationMeta _createdMeta = const VerificationMeta('created');
  @override
  late final GeneratedColumn<String> created = GeneratedColumn<String>(
    'created',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    programId,
    employer,
    claim,
    sourceId,
    sourceUrl,
    sourceTitle,
    sourceDate,
    fetchedAt,
    quote,
    status,
    kind,
    staleAfter,
    origin,
    created,
    updated,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_facts';
  @override
  VerificationContext validateIntegrity(Insertable<FactCard> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('program_id')) {
      context.handle(_programIdMeta, programId.isAcceptableOrUnknown(data['program_id']!, _programIdMeta));
    } else if (isInserting) {
      context.missing(_programIdMeta);
    }
    if (data.containsKey('employer')) {
      context.handle(_employerMeta, employer.isAcceptableOrUnknown(data['employer']!, _employerMeta));
    }
    if (data.containsKey('claim')) {
      context.handle(_claimMeta, claim.isAcceptableOrUnknown(data['claim']!, _claimMeta));
    } else if (isInserting) {
      context.missing(_claimMeta);
    }
    if (data.containsKey('source_id')) {
      context.handle(_sourceIdMeta, sourceId.isAcceptableOrUnknown(data['source_id']!, _sourceIdMeta));
    }
    if (data.containsKey('source_url')) {
      context.handle(_sourceUrlMeta, sourceUrl.isAcceptableOrUnknown(data['source_url']!, _sourceUrlMeta));
    }
    if (data.containsKey('source_title')) {
      context.handle(
        _sourceTitleMeta,
        sourceTitle.isAcceptableOrUnknown(data['source_title']!, _sourceTitleMeta),
      );
    }
    if (data.containsKey('source_date')) {
      context.handle(
        _sourceDateMeta,
        sourceDate.isAcceptableOrUnknown(data['source_date']!, _sourceDateMeta),
      );
    }
    if (data.containsKey('fetched_at')) {
      context.handle(_fetchedAtMeta, fetchedAt.isAcceptableOrUnknown(data['fetched_at']!, _fetchedAtMeta));
    }
    if (data.containsKey('quote')) {
      context.handle(_quoteMeta, quote.isAcceptableOrUnknown(data['quote']!, _quoteMeta));
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta, status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    }
    if (data.containsKey('stale_after')) {
      context.handle(
        _staleAfterMeta,
        staleAfter.isAcceptableOrUnknown(data['stale_after']!, _staleAfterMeta),
      );
    }
    if (data.containsKey('origin')) {
      context.handle(_originMeta, origin.isAcceptableOrUnknown(data['origin']!, _originMeta));
    }
    if (data.containsKey('created')) {
      context.handle(_createdMeta, created.isAcceptableOrUnknown(data['created']!, _createdMeta));
    } else if (isInserting) {
      context.missing(_createdMeta);
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FactCard map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FactCard(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      programId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}program_id'],
      )!,
      employer: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}employer'])!,
      claim: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}claim'])!,
      sourceId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source_id'])!,
      sourceUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_url'],
      )!,
      sourceTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_title'],
      )!,
      sourceDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_date'],
      )!,
      fetchedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fetched_at'],
      )!,
      quote: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}quote'])!,
      status: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}status'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      staleAfter: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stale_after'],
      )!,
      origin: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}origin'])!,
      created: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}created'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $LearnFactsTable createAlias(String alias) {
    return $LearnFactsTable(attachedDatabase, alias);
  }
}

class FactCard extends DataClass implements Insertable<FactCard> {
  final String id;
  final String hlc;
  final bool deleted;
  final String programId;
  final String employer;
  final String claim;

  /// The [LearnFactSources] row the quote was checked against, '' when none.
  final String sourceId;
  final String sourceUrl;
  final String sourceTitle;

  /// The source's own date (yyyy-MM-dd), '' when not known.
  final String sourceDate;

  /// When the source was read (an ISO time), '' when it never was.
  final String fetchedAt;

  /// The exact supporting sentence, '' when there is none yet.
  final String quote;
  final String status;

  /// One of `factKinds` in dossier.dart.
  final String kind;

  /// yyyy-MM-dd from which the card is flagged as maybe out of date, set
  /// by its kind's source cycle (see `staleAfterFor`).
  final String staleAfter;

  /// Who proposed it: `you`, `ai`, `udyoga` or `reader`.
  final String origin;
  final String created;
  final String updated;
  const FactCard({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.programId,
    required this.employer,
    required this.claim,
    required this.sourceId,
    required this.sourceUrl,
    required this.sourceTitle,
    required this.sourceDate,
    required this.fetchedAt,
    required this.quote,
    required this.status,
    required this.kind,
    required this.staleAfter,
    required this.origin,
    required this.created,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['program_id'] = Variable<String>(programId);
    map['employer'] = Variable<String>(employer);
    map['claim'] = Variable<String>(claim);
    map['source_id'] = Variable<String>(sourceId);
    map['source_url'] = Variable<String>(sourceUrl);
    map['source_title'] = Variable<String>(sourceTitle);
    map['source_date'] = Variable<String>(sourceDate);
    map['fetched_at'] = Variable<String>(fetchedAt);
    map['quote'] = Variable<String>(quote);
    map['status'] = Variable<String>(status);
    map['kind'] = Variable<String>(kind);
    map['stale_after'] = Variable<String>(staleAfter);
    map['origin'] = Variable<String>(origin);
    map['created'] = Variable<String>(created);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  LearnFactsCompanion toCompanion(bool nullToAbsent) {
    return LearnFactsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      programId: Value(programId),
      employer: Value(employer),
      claim: Value(claim),
      sourceId: Value(sourceId),
      sourceUrl: Value(sourceUrl),
      sourceTitle: Value(sourceTitle),
      sourceDate: Value(sourceDate),
      fetchedAt: Value(fetchedAt),
      quote: Value(quote),
      status: Value(status),
      kind: Value(kind),
      staleAfter: Value(staleAfter),
      origin: Value(origin),
      created: Value(created),
      updated: Value(updated),
    );
  }

  factory FactCard.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FactCard(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      programId: serializer.fromJson<String>(json['programId']),
      employer: serializer.fromJson<String>(json['employer']),
      claim: serializer.fromJson<String>(json['claim']),
      sourceId: serializer.fromJson<String>(json['sourceId']),
      sourceUrl: serializer.fromJson<String>(json['sourceUrl']),
      sourceTitle: serializer.fromJson<String>(json['sourceTitle']),
      sourceDate: serializer.fromJson<String>(json['sourceDate']),
      fetchedAt: serializer.fromJson<String>(json['fetchedAt']),
      quote: serializer.fromJson<String>(json['quote']),
      status: serializer.fromJson<String>(json['status']),
      kind: serializer.fromJson<String>(json['kind']),
      staleAfter: serializer.fromJson<String>(json['staleAfter']),
      origin: serializer.fromJson<String>(json['origin']),
      created: serializer.fromJson<String>(json['created']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'programId': serializer.toJson<String>(programId),
      'employer': serializer.toJson<String>(employer),
      'claim': serializer.toJson<String>(claim),
      'sourceId': serializer.toJson<String>(sourceId),
      'sourceUrl': serializer.toJson<String>(sourceUrl),
      'sourceTitle': serializer.toJson<String>(sourceTitle),
      'sourceDate': serializer.toJson<String>(sourceDate),
      'fetchedAt': serializer.toJson<String>(fetchedAt),
      'quote': serializer.toJson<String>(quote),
      'status': serializer.toJson<String>(status),
      'kind': serializer.toJson<String>(kind),
      'staleAfter': serializer.toJson<String>(staleAfter),
      'origin': serializer.toJson<String>(origin),
      'created': serializer.toJson<String>(created),
      'updated': serializer.toJson<String>(updated),
    };
  }

  FactCard copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? programId,
    String? employer,
    String? claim,
    String? sourceId,
    String? sourceUrl,
    String? sourceTitle,
    String? sourceDate,
    String? fetchedAt,
    String? quote,
    String? status,
    String? kind,
    String? staleAfter,
    String? origin,
    String? created,
    String? updated,
  }) => FactCard(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    programId: programId ?? this.programId,
    employer: employer ?? this.employer,
    claim: claim ?? this.claim,
    sourceId: sourceId ?? this.sourceId,
    sourceUrl: sourceUrl ?? this.sourceUrl,
    sourceTitle: sourceTitle ?? this.sourceTitle,
    sourceDate: sourceDate ?? this.sourceDate,
    fetchedAt: fetchedAt ?? this.fetchedAt,
    quote: quote ?? this.quote,
    status: status ?? this.status,
    kind: kind ?? this.kind,
    staleAfter: staleAfter ?? this.staleAfter,
    origin: origin ?? this.origin,
    created: created ?? this.created,
    updated: updated ?? this.updated,
  );
  FactCard copyWithCompanion(LearnFactsCompanion data) {
    return FactCard(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      programId: data.programId.present ? data.programId.value : this.programId,
      employer: data.employer.present ? data.employer.value : this.employer,
      claim: data.claim.present ? data.claim.value : this.claim,
      sourceId: data.sourceId.present ? data.sourceId.value : this.sourceId,
      sourceUrl: data.sourceUrl.present ? data.sourceUrl.value : this.sourceUrl,
      sourceTitle: data.sourceTitle.present ? data.sourceTitle.value : this.sourceTitle,
      sourceDate: data.sourceDate.present ? data.sourceDate.value : this.sourceDate,
      fetchedAt: data.fetchedAt.present ? data.fetchedAt.value : this.fetchedAt,
      quote: data.quote.present ? data.quote.value : this.quote,
      status: data.status.present ? data.status.value : this.status,
      kind: data.kind.present ? data.kind.value : this.kind,
      staleAfter: data.staleAfter.present ? data.staleAfter.value : this.staleAfter,
      origin: data.origin.present ? data.origin.value : this.origin,
      created: data.created.present ? data.created.value : this.created,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FactCard(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('employer: $employer, ')
          ..write('claim: $claim, ')
          ..write('sourceId: $sourceId, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('sourceTitle: $sourceTitle, ')
          ..write('sourceDate: $sourceDate, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('quote: $quote, ')
          ..write('status: $status, ')
          ..write('kind: $kind, ')
          ..write('staleAfter: $staleAfter, ')
          ..write('origin: $origin, ')
          ..write('created: $created, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    hlc,
    deleted,
    programId,
    employer,
    claim,
    sourceId,
    sourceUrl,
    sourceTitle,
    sourceDate,
    fetchedAt,
    quote,
    status,
    kind,
    staleAfter,
    origin,
    created,
    updated,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FactCard &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.programId == this.programId &&
          other.employer == this.employer &&
          other.claim == this.claim &&
          other.sourceId == this.sourceId &&
          other.sourceUrl == this.sourceUrl &&
          other.sourceTitle == this.sourceTitle &&
          other.sourceDate == this.sourceDate &&
          other.fetchedAt == this.fetchedAt &&
          other.quote == this.quote &&
          other.status == this.status &&
          other.kind == this.kind &&
          other.staleAfter == this.staleAfter &&
          other.origin == this.origin &&
          other.created == this.created &&
          other.updated == this.updated);
}

class LearnFactsCompanion extends UpdateCompanion<FactCard> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> programId;
  final Value<String> employer;
  final Value<String> claim;
  final Value<String> sourceId;
  final Value<String> sourceUrl;
  final Value<String> sourceTitle;
  final Value<String> sourceDate;
  final Value<String> fetchedAt;
  final Value<String> quote;
  final Value<String> status;
  final Value<String> kind;
  final Value<String> staleAfter;
  final Value<String> origin;
  final Value<String> created;
  final Value<String> updated;
  final Value<int> rowid;
  const LearnFactsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.programId = const Value.absent(),
    this.employer = const Value.absent(),
    this.claim = const Value.absent(),
    this.sourceId = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.sourceTitle = const Value.absent(),
    this.sourceDate = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.quote = const Value.absent(),
    this.status = const Value.absent(),
    this.kind = const Value.absent(),
    this.staleAfter = const Value.absent(),
    this.origin = const Value.absent(),
    this.created = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnFactsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String programId,
    this.employer = const Value.absent(),
    required String claim,
    this.sourceId = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.sourceTitle = const Value.absent(),
    this.sourceDate = const Value.absent(),
    this.fetchedAt = const Value.absent(),
    this.quote = const Value.absent(),
    this.status = const Value.absent(),
    this.kind = const Value.absent(),
    this.staleAfter = const Value.absent(),
    this.origin = const Value.absent(),
    required String created,
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       programId = Value(programId),
       claim = Value(claim),
       created = Value(created),
       updated = Value(updated);
  static Insertable<FactCard> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? programId,
    Expression<String>? employer,
    Expression<String>? claim,
    Expression<String>? sourceId,
    Expression<String>? sourceUrl,
    Expression<String>? sourceTitle,
    Expression<String>? sourceDate,
    Expression<String>? fetchedAt,
    Expression<String>? quote,
    Expression<String>? status,
    Expression<String>? kind,
    Expression<String>? staleAfter,
    Expression<String>? origin,
    Expression<String>? created,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (programId != null) 'program_id': programId,
      if (employer != null) 'employer': employer,
      if (claim != null) 'claim': claim,
      if (sourceId != null) 'source_id': sourceId,
      if (sourceUrl != null) 'source_url': sourceUrl,
      if (sourceTitle != null) 'source_title': sourceTitle,
      if (sourceDate != null) 'source_date': sourceDate,
      if (fetchedAt != null) 'fetched_at': fetchedAt,
      if (quote != null) 'quote': quote,
      if (status != null) 'status': status,
      if (kind != null) 'kind': kind,
      if (staleAfter != null) 'stale_after': staleAfter,
      if (origin != null) 'origin': origin,
      if (created != null) 'created': created,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnFactsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? programId,
    Value<String>? employer,
    Value<String>? claim,
    Value<String>? sourceId,
    Value<String>? sourceUrl,
    Value<String>? sourceTitle,
    Value<String>? sourceDate,
    Value<String>? fetchedAt,
    Value<String>? quote,
    Value<String>? status,
    Value<String>? kind,
    Value<String>? staleAfter,
    Value<String>? origin,
    Value<String>? created,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return LearnFactsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      programId: programId ?? this.programId,
      employer: employer ?? this.employer,
      claim: claim ?? this.claim,
      sourceId: sourceId ?? this.sourceId,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      sourceTitle: sourceTitle ?? this.sourceTitle,
      sourceDate: sourceDate ?? this.sourceDate,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      quote: quote ?? this.quote,
      status: status ?? this.status,
      kind: kind ?? this.kind,
      staleAfter: staleAfter ?? this.staleAfter,
      origin: origin ?? this.origin,
      created: created ?? this.created,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (programId.present) {
      map['program_id'] = Variable<String>(programId.value);
    }
    if (employer.present) {
      map['employer'] = Variable<String>(employer.value);
    }
    if (claim.present) {
      map['claim'] = Variable<String>(claim.value);
    }
    if (sourceId.present) {
      map['source_id'] = Variable<String>(sourceId.value);
    }
    if (sourceUrl.present) {
      map['source_url'] = Variable<String>(sourceUrl.value);
    }
    if (sourceTitle.present) {
      map['source_title'] = Variable<String>(sourceTitle.value);
    }
    if (sourceDate.present) {
      map['source_date'] = Variable<String>(sourceDate.value);
    }
    if (fetchedAt.present) {
      map['fetched_at'] = Variable<String>(fetchedAt.value);
    }
    if (quote.present) {
      map['quote'] = Variable<String>(quote.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (staleAfter.present) {
      map['stale_after'] = Variable<String>(staleAfter.value);
    }
    if (origin.present) {
      map['origin'] = Variable<String>(origin.value);
    }
    if (created.present) {
      map['created'] = Variable<String>(created.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnFactsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('programId: $programId, ')
          ..write('employer: $employer, ')
          ..write('claim: $claim, ')
          ..write('sourceId: $sourceId, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('sourceTitle: $sourceTitle, ')
          ..write('sourceDate: $sourceDate, ')
          ..write('fetchedAt: $fetchedAt, ')
          ..write('quote: $quote, ')
          ..write('status: $status, ')
          ..write('kind: $kind, ')
          ..write('staleAfter: $staleAfter, ')
          ..write('origin: $origin, ')
          ..write('created: $created, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnUnlocksTable extends LearnUnlocks with TableInfo<$LearnUnlocksTable, Unlock> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnUnlocksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, day];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_unlocks';
  @override
  VerificationContext validateIntegrity(Insertable<Unlock> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('day')) {
      context.handle(_dayMeta, day.isAcceptableOrUnknown(data['day']!, _dayMeta));
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Unlock map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Unlock(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      day: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}day'])!,
    );
  }

  @override
  $LearnUnlocksTable createAlias(String alias) {
    return $LearnUnlocksTable(attachedDatabase, alias);
  }
}

class Unlock extends DataClass implements Insertable<Unlock> {
  final String id;
  final String hlc;
  final bool deleted;
  final String day;
  const Unlock({required this.id, required this.hlc, required this.deleted, required this.day});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['day'] = Variable<String>(day);
    return map;
  }

  LearnUnlocksCompanion toCompanion(bool nullToAbsent) {
    return LearnUnlocksCompanion(id: Value(id), hlc: Value(hlc), deleted: Value(deleted), day: Value(day));
  }

  factory Unlock.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Unlock(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      day: serializer.fromJson<String>(json['day']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'day': serializer.toJson<String>(day),
    };
  }

  Unlock copyWith({String? id, String? hlc, bool? deleted, String? day}) =>
      Unlock(id: id ?? this.id, hlc: hlc ?? this.hlc, deleted: deleted ?? this.deleted, day: day ?? this.day);
  Unlock copyWithCompanion(LearnUnlocksCompanion data) {
    return Unlock(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      day: data.day.present ? data.day.value : this.day,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Unlock(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('day: $day')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, day);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Unlock &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.day == this.day);
}

class LearnUnlocksCompanion extends UpdateCompanion<Unlock> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> day;
  final Value<int> rowid;
  const LearnUnlocksCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.day = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnUnlocksCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String day,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       day = Value(day);
  static Insertable<Unlock> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? day,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (day != null) 'day': day,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnUnlocksCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? day,
    Value<int>? rowid,
  }) {
    return LearnUnlocksCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      day: day ?? this.day,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnUnlocksCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('day: $day, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnCardsTable extends LearnCards with TableInfo<$LearnCardsTable, Flashcard> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnCardsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _frontMeta = const VerificationMeta('front');
  @override
  late final GeneratedColumn<String> front = GeneratedColumn<String>(
    'front',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _backMeta = const VerificationMeta('back');
  @override
  late final GeneratedColumn<String> back = GeneratedColumn<String>(
    'back',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deckMeta = const VerificationMeta('deck');
  @override
  late final GeneratedColumn<String> deck = GeneratedColumn<String>(
    'deck',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('General'),
  );
  static const VerificationMeta _courseIdMeta = const VerificationMeta('courseId');
  @override
  late final GeneratedColumn<String> courseId = GeneratedColumn<String>(
    'course_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _imageMeta = const VerificationMeta('image');
  @override
  late final GeneratedColumn<String> image = GeneratedColumn<String>(
    'image',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _audioMeta = const VerificationMeta('audio');
  @override
  late final GeneratedColumn<String> audio = GeneratedColumn<String>(
    'audio',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _dueMeta = const VerificationMeta('due');
  @override
  late final GeneratedColumn<String> due = GeneratedColumn<String>(
    'due',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _intervalMeta = const VerificationMeta('interval');
  @override
  late final GeneratedColumn<int> interval = GeneratedColumn<int>(
    'interval',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _easeMeta = const VerificationMeta('ease');
  @override
  late final GeneratedColumn<double> ease = GeneratedColumn<double>(
    'ease',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(2.5),
  );
  static const VerificationMeta _repsMeta = const VerificationMeta('reps');
  @override
  late final GeneratedColumn<int> reps = GeneratedColumn<int>(
    'reps',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lapsesMeta = const VerificationMeta('lapses');
  @override
  late final GeneratedColumn<int> lapses = GeneratedColumn<int>(
    'lapses',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdMeta = const VerificationMeta('created');
  @override
  late final GeneratedColumn<String> created = GeneratedColumn<String>(
    'created',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _refMeta = const VerificationMeta('ref');
  @override
  late final GeneratedColumn<String> ref = GeneratedColumn<String>(
    'ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _planMeta = const VerificationMeta('plan');
  @override
  late final GeneratedColumn<String> plan = GeneratedColumn<String>(
    'plan',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _retiredMeta = const VerificationMeta('retired');
  @override
  late final GeneratedColumn<String> retired = GeneratedColumn<String>(
    'retired',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    hlc,
    deleted,
    front,
    back,
    deck,
    courseId,
    image,
    audio,
    due,
    interval,
    ease,
    reps,
    lapses,
    created,
    ref,
    plan,
    retired,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_cards';
  @override
  VerificationContext validateIntegrity(Insertable<Flashcard> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('front')) {
      context.handle(_frontMeta, front.isAcceptableOrUnknown(data['front']!, _frontMeta));
    } else if (isInserting) {
      context.missing(_frontMeta);
    }
    if (data.containsKey('back')) {
      context.handle(_backMeta, back.isAcceptableOrUnknown(data['back']!, _backMeta));
    } else if (isInserting) {
      context.missing(_backMeta);
    }
    if (data.containsKey('deck')) {
      context.handle(_deckMeta, deck.isAcceptableOrUnknown(data['deck']!, _deckMeta));
    }
    if (data.containsKey('course_id')) {
      context.handle(_courseIdMeta, courseId.isAcceptableOrUnknown(data['course_id']!, _courseIdMeta));
    }
    if (data.containsKey('image')) {
      context.handle(_imageMeta, image.isAcceptableOrUnknown(data['image']!, _imageMeta));
    }
    if (data.containsKey('audio')) {
      context.handle(_audioMeta, audio.isAcceptableOrUnknown(data['audio']!, _audioMeta));
    }
    if (data.containsKey('due')) {
      context.handle(_dueMeta, due.isAcceptableOrUnknown(data['due']!, _dueMeta));
    } else if (isInserting) {
      context.missing(_dueMeta);
    }
    if (data.containsKey('interval')) {
      context.handle(_intervalMeta, interval.isAcceptableOrUnknown(data['interval']!, _intervalMeta));
    }
    if (data.containsKey('ease')) {
      context.handle(_easeMeta, ease.isAcceptableOrUnknown(data['ease']!, _easeMeta));
    }
    if (data.containsKey('reps')) {
      context.handle(_repsMeta, reps.isAcceptableOrUnknown(data['reps']!, _repsMeta));
    }
    if (data.containsKey('lapses')) {
      context.handle(_lapsesMeta, lapses.isAcceptableOrUnknown(data['lapses']!, _lapsesMeta));
    }
    if (data.containsKey('created')) {
      context.handle(_createdMeta, created.isAcceptableOrUnknown(data['created']!, _createdMeta));
    } else if (isInserting) {
      context.missing(_createdMeta);
    }
    if (data.containsKey('ref')) {
      context.handle(_refMeta, ref.isAcceptableOrUnknown(data['ref']!, _refMeta));
    }
    if (data.containsKey('plan')) {
      context.handle(_planMeta, plan.isAcceptableOrUnknown(data['plan']!, _planMeta));
    }
    if (data.containsKey('retired')) {
      context.handle(_retiredMeta, retired.isAcceptableOrUnknown(data['retired']!, _retiredMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Flashcard map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Flashcard(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      front: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}front'])!,
      back: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}back'])!,
      deck: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}deck'])!,
      courseId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}course_id']),
      image: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}image'])!,
      audio: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}audio'])!,
      due: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}due'])!,
      interval: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}interval'])!,
      ease: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}ease'])!,
      reps: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}reps'])!,
      lapses: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}lapses'])!,
      created: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}created'])!,
      ref: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}ref'])!,
      plan: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}plan'])!,
      retired: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}retired'])!,
    );
  }

  @override
  $LearnCardsTable createAlias(String alias) {
    return $LearnCardsTable(attachedDatabase, alias);
  }
}

class Flashcard extends DataClass implements Insertable<Flashcard> {
  final String id;
  final String hlc;
  final bool deleted;
  final String front;
  final String back;
  final String deck;
  final String? courseId;

  /// Optional media, each a web address or a file path on this device. A
  /// cloze card hides `{{c1::answer}}` spans in [front] instead of using [back].
  final String image;
  final String audio;

  /// The day it is next shown.
  final String due;

  /// Days between the last review and [due]; 0 while new or relearning.
  final int interval;
  final double ease;

  /// Recalls in a row since it was last forgotten.
  final int reps;
  final int lapses;
  final String created;

  /// The sending app's stable id for a card that came in a study plan
  /// (for example `udyoga.story.<id>`), '' otherwise. When the plan comes
  /// again, the card with the same ref is updated in place and keeps its
  /// schedule and reviews.
  final String ref;

  /// The plan a [ref] card came from (its title in lower case), '' for the
  /// user's own cards.
  final String plan;

  /// The day the card's plan came again without it (the story was deleted
  /// in the sending app), '' while it is in use. A retired card is kept
  /// with its reviews but no longer shown for review.
  final String retired;
  const Flashcard({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.front,
    required this.back,
    required this.deck,
    this.courseId,
    required this.image,
    required this.audio,
    required this.due,
    required this.interval,
    required this.ease,
    required this.reps,
    required this.lapses,
    required this.created,
    required this.ref,
    required this.plan,
    required this.retired,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['front'] = Variable<String>(front);
    map['back'] = Variable<String>(back);
    map['deck'] = Variable<String>(deck);
    if (!nullToAbsent || courseId != null) {
      map['course_id'] = Variable<String>(courseId);
    }
    map['image'] = Variable<String>(image);
    map['audio'] = Variable<String>(audio);
    map['due'] = Variable<String>(due);
    map['interval'] = Variable<int>(interval);
    map['ease'] = Variable<double>(ease);
    map['reps'] = Variable<int>(reps);
    map['lapses'] = Variable<int>(lapses);
    map['created'] = Variable<String>(created);
    map['ref'] = Variable<String>(ref);
    map['plan'] = Variable<String>(plan);
    map['retired'] = Variable<String>(retired);
    return map;
  }

  LearnCardsCompanion toCompanion(bool nullToAbsent) {
    return LearnCardsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      front: Value(front),
      back: Value(back),
      deck: Value(deck),
      courseId: courseId == null && nullToAbsent ? const Value.absent() : Value(courseId),
      image: Value(image),
      audio: Value(audio),
      due: Value(due),
      interval: Value(interval),
      ease: Value(ease),
      reps: Value(reps),
      lapses: Value(lapses),
      created: Value(created),
      ref: Value(ref),
      plan: Value(plan),
      retired: Value(retired),
    );
  }

  factory Flashcard.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Flashcard(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      front: serializer.fromJson<String>(json['front']),
      back: serializer.fromJson<String>(json['back']),
      deck: serializer.fromJson<String>(json['deck']),
      courseId: serializer.fromJson<String?>(json['courseId']),
      image: serializer.fromJson<String>(json['image']),
      audio: serializer.fromJson<String>(json['audio']),
      due: serializer.fromJson<String>(json['due']),
      interval: serializer.fromJson<int>(json['interval']),
      ease: serializer.fromJson<double>(json['ease']),
      reps: serializer.fromJson<int>(json['reps']),
      lapses: serializer.fromJson<int>(json['lapses']),
      created: serializer.fromJson<String>(json['created']),
      ref: serializer.fromJson<String>(json['ref']),
      plan: serializer.fromJson<String>(json['plan']),
      retired: serializer.fromJson<String>(json['retired']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'front': serializer.toJson<String>(front),
      'back': serializer.toJson<String>(back),
      'deck': serializer.toJson<String>(deck),
      'courseId': serializer.toJson<String?>(courseId),
      'image': serializer.toJson<String>(image),
      'audio': serializer.toJson<String>(audio),
      'due': serializer.toJson<String>(due),
      'interval': serializer.toJson<int>(interval),
      'ease': serializer.toJson<double>(ease),
      'reps': serializer.toJson<int>(reps),
      'lapses': serializer.toJson<int>(lapses),
      'created': serializer.toJson<String>(created),
      'ref': serializer.toJson<String>(ref),
      'plan': serializer.toJson<String>(plan),
      'retired': serializer.toJson<String>(retired),
    };
  }

  Flashcard copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? front,
    String? back,
    String? deck,
    Value<String?> courseId = const Value.absent(),
    String? image,
    String? audio,
    String? due,
    int? interval,
    double? ease,
    int? reps,
    int? lapses,
    String? created,
    String? ref,
    String? plan,
    String? retired,
  }) => Flashcard(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    front: front ?? this.front,
    back: back ?? this.back,
    deck: deck ?? this.deck,
    courseId: courseId.present ? courseId.value : this.courseId,
    image: image ?? this.image,
    audio: audio ?? this.audio,
    due: due ?? this.due,
    interval: interval ?? this.interval,
    ease: ease ?? this.ease,
    reps: reps ?? this.reps,
    lapses: lapses ?? this.lapses,
    created: created ?? this.created,
    ref: ref ?? this.ref,
    plan: plan ?? this.plan,
    retired: retired ?? this.retired,
  );
  Flashcard copyWithCompanion(LearnCardsCompanion data) {
    return Flashcard(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      front: data.front.present ? data.front.value : this.front,
      back: data.back.present ? data.back.value : this.back,
      deck: data.deck.present ? data.deck.value : this.deck,
      courseId: data.courseId.present ? data.courseId.value : this.courseId,
      image: data.image.present ? data.image.value : this.image,
      audio: data.audio.present ? data.audio.value : this.audio,
      due: data.due.present ? data.due.value : this.due,
      interval: data.interval.present ? data.interval.value : this.interval,
      ease: data.ease.present ? data.ease.value : this.ease,
      reps: data.reps.present ? data.reps.value : this.reps,
      lapses: data.lapses.present ? data.lapses.value : this.lapses,
      created: data.created.present ? data.created.value : this.created,
      ref: data.ref.present ? data.ref.value : this.ref,
      plan: data.plan.present ? data.plan.value : this.plan,
      retired: data.retired.present ? data.retired.value : this.retired,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Flashcard(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('front: $front, ')
          ..write('back: $back, ')
          ..write('deck: $deck, ')
          ..write('courseId: $courseId, ')
          ..write('image: $image, ')
          ..write('audio: $audio, ')
          ..write('due: $due, ')
          ..write('interval: $interval, ')
          ..write('ease: $ease, ')
          ..write('reps: $reps, ')
          ..write('lapses: $lapses, ')
          ..write('created: $created, ')
          ..write('ref: $ref, ')
          ..write('plan: $plan, ')
          ..write('retired: $retired')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    hlc,
    deleted,
    front,
    back,
    deck,
    courseId,
    image,
    audio,
    due,
    interval,
    ease,
    reps,
    lapses,
    created,
    ref,
    plan,
    retired,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Flashcard &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.front == this.front &&
          other.back == this.back &&
          other.deck == this.deck &&
          other.courseId == this.courseId &&
          other.image == this.image &&
          other.audio == this.audio &&
          other.due == this.due &&
          other.interval == this.interval &&
          other.ease == this.ease &&
          other.reps == this.reps &&
          other.lapses == this.lapses &&
          other.created == this.created &&
          other.ref == this.ref &&
          other.plan == this.plan &&
          other.retired == this.retired);
}

class LearnCardsCompanion extends UpdateCompanion<Flashcard> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> front;
  final Value<String> back;
  final Value<String> deck;
  final Value<String?> courseId;
  final Value<String> image;
  final Value<String> audio;
  final Value<String> due;
  final Value<int> interval;
  final Value<double> ease;
  final Value<int> reps;
  final Value<int> lapses;
  final Value<String> created;
  final Value<String> ref;
  final Value<String> plan;
  final Value<String> retired;
  final Value<int> rowid;
  const LearnCardsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.front = const Value.absent(),
    this.back = const Value.absent(),
    this.deck = const Value.absent(),
    this.courseId = const Value.absent(),
    this.image = const Value.absent(),
    this.audio = const Value.absent(),
    this.due = const Value.absent(),
    this.interval = const Value.absent(),
    this.ease = const Value.absent(),
    this.reps = const Value.absent(),
    this.lapses = const Value.absent(),
    this.created = const Value.absent(),
    this.ref = const Value.absent(),
    this.plan = const Value.absent(),
    this.retired = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnCardsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String front,
    required String back,
    this.deck = const Value.absent(),
    this.courseId = const Value.absent(),
    this.image = const Value.absent(),
    this.audio = const Value.absent(),
    required String due,
    this.interval = const Value.absent(),
    this.ease = const Value.absent(),
    this.reps = const Value.absent(),
    this.lapses = const Value.absent(),
    required String created,
    this.ref = const Value.absent(),
    this.plan = const Value.absent(),
    this.retired = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       front = Value(front),
       back = Value(back),
       due = Value(due),
       created = Value(created);
  static Insertable<Flashcard> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? front,
    Expression<String>? back,
    Expression<String>? deck,
    Expression<String>? courseId,
    Expression<String>? image,
    Expression<String>? audio,
    Expression<String>? due,
    Expression<int>? interval,
    Expression<double>? ease,
    Expression<int>? reps,
    Expression<int>? lapses,
    Expression<String>? created,
    Expression<String>? ref,
    Expression<String>? plan,
    Expression<String>? retired,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (front != null) 'front': front,
      if (back != null) 'back': back,
      if (deck != null) 'deck': deck,
      if (courseId != null) 'course_id': courseId,
      if (image != null) 'image': image,
      if (audio != null) 'audio': audio,
      if (due != null) 'due': due,
      if (interval != null) 'interval': interval,
      if (ease != null) 'ease': ease,
      if (reps != null) 'reps': reps,
      if (lapses != null) 'lapses': lapses,
      if (created != null) 'created': created,
      if (ref != null) 'ref': ref,
      if (plan != null) 'plan': plan,
      if (retired != null) 'retired': retired,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnCardsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? front,
    Value<String>? back,
    Value<String>? deck,
    Value<String?>? courseId,
    Value<String>? image,
    Value<String>? audio,
    Value<String>? due,
    Value<int>? interval,
    Value<double>? ease,
    Value<int>? reps,
    Value<int>? lapses,
    Value<String>? created,
    Value<String>? ref,
    Value<String>? plan,
    Value<String>? retired,
    Value<int>? rowid,
  }) {
    return LearnCardsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      front: front ?? this.front,
      back: back ?? this.back,
      deck: deck ?? this.deck,
      courseId: courseId ?? this.courseId,
      image: image ?? this.image,
      audio: audio ?? this.audio,
      due: due ?? this.due,
      interval: interval ?? this.interval,
      ease: ease ?? this.ease,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      created: created ?? this.created,
      ref: ref ?? this.ref,
      plan: plan ?? this.plan,
      retired: retired ?? this.retired,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (front.present) {
      map['front'] = Variable<String>(front.value);
    }
    if (back.present) {
      map['back'] = Variable<String>(back.value);
    }
    if (deck.present) {
      map['deck'] = Variable<String>(deck.value);
    }
    if (courseId.present) {
      map['course_id'] = Variable<String>(courseId.value);
    }
    if (image.present) {
      map['image'] = Variable<String>(image.value);
    }
    if (audio.present) {
      map['audio'] = Variable<String>(audio.value);
    }
    if (due.present) {
      map['due'] = Variable<String>(due.value);
    }
    if (interval.present) {
      map['interval'] = Variable<int>(interval.value);
    }
    if (ease.present) {
      map['ease'] = Variable<double>(ease.value);
    }
    if (reps.present) {
      map['reps'] = Variable<int>(reps.value);
    }
    if (lapses.present) {
      map['lapses'] = Variable<int>(lapses.value);
    }
    if (created.present) {
      map['created'] = Variable<String>(created.value);
    }
    if (ref.present) {
      map['ref'] = Variable<String>(ref.value);
    }
    if (plan.present) {
      map['plan'] = Variable<String>(plan.value);
    }
    if (retired.present) {
      map['retired'] = Variable<String>(retired.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnCardsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('front: $front, ')
          ..write('back: $back, ')
          ..write('deck: $deck, ')
          ..write('courseId: $courseId, ')
          ..write('image: $image, ')
          ..write('audio: $audio, ')
          ..write('due: $due, ')
          ..write('interval: $interval, ')
          ..write('ease: $ease, ')
          ..write('reps: $reps, ')
          ..write('lapses: $lapses, ')
          ..write('created: $created, ')
          ..write('ref: $ref, ')
          ..write('plan: $plan, ')
          ..write('retired: $retired, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearnReviewsTable extends LearnReviews with TableInfo<$LearnReviewsTable, CardReview> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearnReviewsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _cardIdMeta = const VerificationMeta('cardId');
  @override
  late final GeneratedColumn<String> cardId = GeneratedColumn<String>(
    'card_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<String> day = GeneratedColumn<String>(
    'day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _gradeMeta = const VerificationMeta('grade');
  @override
  late final GeneratedColumn<int> grade = GeneratedColumn<int>(
    'grade',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, cardId, day, grade];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learn_reviews';
  @override
  VerificationContext validateIntegrity(Insertable<CardReview> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('card_id')) {
      context.handle(_cardIdMeta, cardId.isAcceptableOrUnknown(data['card_id']!, _cardIdMeta));
    } else if (isInserting) {
      context.missing(_cardIdMeta);
    }
    if (data.containsKey('day')) {
      context.handle(_dayMeta, day.isAcceptableOrUnknown(data['day']!, _dayMeta));
    } else if (isInserting) {
      context.missing(_dayMeta);
    }
    if (data.containsKey('grade')) {
      context.handle(_gradeMeta, grade.isAcceptableOrUnknown(data['grade']!, _gradeMeta));
    } else if (isInserting) {
      context.missing(_gradeMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CardReview map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CardReview(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      cardId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}card_id'])!,
      day: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}day'])!,
      grade: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}grade'])!,
    );
  }

  @override
  $LearnReviewsTable createAlias(String alias) {
    return $LearnReviewsTable(attachedDatabase, alias);
  }
}

class CardReview extends DataClass implements Insertable<CardReview> {
  final String id;
  final String hlc;
  final bool deleted;
  final String cardId;
  final String day;

  /// 0 again, 1 hard, 2 good, 3 easy.
  final int grade;
  const CardReview({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.cardId,
    required this.day,
    required this.grade,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['card_id'] = Variable<String>(cardId);
    map['day'] = Variable<String>(day);
    map['grade'] = Variable<int>(grade);
    return map;
  }

  LearnReviewsCompanion toCompanion(bool nullToAbsent) {
    return LearnReviewsCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      cardId: Value(cardId),
      day: Value(day),
      grade: Value(grade),
    );
  }

  factory CardReview.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CardReview(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      cardId: serializer.fromJson<String>(json['cardId']),
      day: serializer.fromJson<String>(json['day']),
      grade: serializer.fromJson<int>(json['grade']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'cardId': serializer.toJson<String>(cardId),
      'day': serializer.toJson<String>(day),
      'grade': serializer.toJson<int>(grade),
    };
  }

  CardReview copyWith({String? id, String? hlc, bool? deleted, String? cardId, String? day, int? grade}) =>
      CardReview(
        id: id ?? this.id,
        hlc: hlc ?? this.hlc,
        deleted: deleted ?? this.deleted,
        cardId: cardId ?? this.cardId,
        day: day ?? this.day,
        grade: grade ?? this.grade,
      );
  CardReview copyWithCompanion(LearnReviewsCompanion data) {
    return CardReview(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      cardId: data.cardId.present ? data.cardId.value : this.cardId,
      day: data.day.present ? data.day.value : this.day,
      grade: data.grade.present ? data.grade.value : this.grade,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CardReview(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('cardId: $cardId, ')
          ..write('day: $day, ')
          ..write('grade: $grade')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, cardId, day, grade);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CardReview &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.cardId == this.cardId &&
          other.day == this.day &&
          other.grade == this.grade);
}

class LearnReviewsCompanion extends UpdateCompanion<CardReview> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> cardId;
  final Value<String> day;
  final Value<int> grade;
  final Value<int> rowid;
  const LearnReviewsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.cardId = const Value.absent(),
    this.day = const Value.absent(),
    this.grade = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearnReviewsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String cardId,
    required String day,
    required int grade,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       cardId = Value(cardId),
       day = Value(day),
       grade = Value(grade);
  static Insertable<CardReview> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? cardId,
    Expression<String>? day,
    Expression<int>? grade,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (cardId != null) 'card_id': cardId,
      if (day != null) 'day': day,
      if (grade != null) 'grade': grade,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearnReviewsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? cardId,
    Value<String>? day,
    Value<int>? grade,
    Value<int>? rowid,
  }) {
    return LearnReviewsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      cardId: cardId ?? this.cardId,
      day: day ?? this.day,
      grade: grade ?? this.grade,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (cardId.present) {
      map['card_id'] = Variable<String>(cardId.value);
    }
    if (day.present) {
      map['day'] = Variable<String>(day.value);
    }
    if (grade.present) {
      map['grade'] = Variable<int>(grade.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearnReviewsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('cardId: $cardId, ')
          ..write('day: $day, ')
          ..write('grade: $grade, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BridgeStudyPlansTable extends BridgeStudyPlans with TableInfo<$BridgeStudyPlansTable, StudyPlan> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BridgeStudyPlansTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _planMeta = const VerificationMeta('plan');
  @override
  late final GeneratedColumn<String> plan = GeneratedColumn<String>(
    'plan',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, source, plan, updated];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bridge_study_plans';
  @override
  VerificationContext validateIntegrity(Insertable<StudyPlan> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('source')) {
      context.handle(_sourceMeta, source.isAcceptableOrUnknown(data['source']!, _sourceMeta));
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('plan')) {
      context.handle(_planMeta, plan.isAcceptableOrUnknown(data['plan']!, _planMeta));
    } else if (isInserting) {
      context.missing(_planMeta);
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StudyPlan map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudyPlan(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      source: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
      plan: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}plan'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $BridgeStudyPlansTable createAlias(String alias) {
    return $BridgeStudyPlansTable(attachedDatabase, alias);
  }
}

class StudyPlan extends DataClass implements Insertable<StudyPlan> {
  final String id;
  final String hlc;
  final bool deleted;

  /// The app that wrote it, as its identity id (`udyoga`).
  final String source;

  /// The plan, as "vidya-curriculum" JSON (version 1).
  final String plan;

  /// When it was last sent (UTC, ISO 8601). Tells the reader it changed.
  final String updated;
  const StudyPlan({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.source,
    required this.plan,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['source'] = Variable<String>(source);
    map['plan'] = Variable<String>(plan);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  BridgeStudyPlansCompanion toCompanion(bool nullToAbsent) {
    return BridgeStudyPlansCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      source: Value(source),
      plan: Value(plan),
      updated: Value(updated),
    );
  }

  factory StudyPlan.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudyPlan(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      source: serializer.fromJson<String>(json['source']),
      plan: serializer.fromJson<String>(json['plan']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'source': serializer.toJson<String>(source),
      'plan': serializer.toJson<String>(plan),
      'updated': serializer.toJson<String>(updated),
    };
  }

  StudyPlan copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? source,
    String? plan,
    String? updated,
  }) => StudyPlan(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    source: source ?? this.source,
    plan: plan ?? this.plan,
    updated: updated ?? this.updated,
  );
  StudyPlan copyWithCompanion(BridgeStudyPlansCompanion data) {
    return StudyPlan(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      source: data.source.present ? data.source.value : this.source,
      plan: data.plan.present ? data.plan.value : this.plan,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudyPlan(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('source: $source, ')
          ..write('plan: $plan, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, source, plan, updated);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudyPlan &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.source == this.source &&
          other.plan == this.plan &&
          other.updated == this.updated);
}

class BridgeStudyPlansCompanion extends UpdateCompanion<StudyPlan> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> source;
  final Value<String> plan;
  final Value<String> updated;
  final Value<int> rowid;
  const BridgeStudyPlansCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.source = const Value.absent(),
    this.plan = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BridgeStudyPlansCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String source,
    required String plan,
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       source = Value(source),
       plan = Value(plan),
       updated = Value(updated);
  static Insertable<StudyPlan> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? source,
    Expression<String>? plan,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (source != null) 'source': source,
      if (plan != null) 'plan': plan,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BridgeStudyPlansCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? source,
    Value<String>? plan,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return BridgeStudyPlansCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      source: source ?? this.source,
      plan: plan ?? this.plan,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (plan.present) {
      map['plan'] = Variable<String>(plan.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BridgeStudyPlansCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('source: $source, ')
          ..write('plan: $plan, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BridgeStudyProgressTable extends BridgeStudyProgress
    with TableInfo<$BridgeStudyProgressTable, StudyProgressRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BridgeStudyProgressTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _planUpdatedMeta = const VerificationMeta('planUpdated');
  @override
  late final GeneratedColumn<String> planUpdated = GeneratedColumn<String>(
    'plan_updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _progressMeta = const VerificationMeta('progress');
  @override
  late final GeneratedColumn<String> progress = GeneratedColumn<String>(
    'progress',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, planUpdated, progress, updated];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bridge_study_progress';
  @override
  VerificationContext validateIntegrity(Insertable<StudyProgressRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('plan_updated')) {
      context.handle(
        _planUpdatedMeta,
        planUpdated.isAcceptableOrUnknown(data['plan_updated']!, _planUpdatedMeta),
      );
    }
    if (data.containsKey('progress')) {
      context.handle(_progressMeta, progress.isAcceptableOrUnknown(data['progress']!, _progressMeta));
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StudyProgressRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudyProgressRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      planUpdated: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}plan_updated'],
      )!,
      progress: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}progress'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $BridgeStudyProgressTable createAlias(String alias) {
    return $BridgeStudyProgressTable(attachedDatabase, alias);
  }
}

class StudyProgressRow extends DataClass implements Insertable<StudyProgressRow> {
  final String id;
  final String hlc;
  final bool deleted;

  /// The `updated` of the plan version added to the learning app; empty
  /// until it is added.
  final String planUpdated;

  /// [StudyProgress] as JSON.
  final String progress;

  /// When the progress last changed (UTC, ISO 8601).
  final String updated;
  const StudyProgressRow({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.planUpdated,
    required this.progress,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['plan_updated'] = Variable<String>(planUpdated);
    map['progress'] = Variable<String>(progress);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  BridgeStudyProgressCompanion toCompanion(bool nullToAbsent) {
    return BridgeStudyProgressCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      planUpdated: Value(planUpdated),
      progress: Value(progress),
      updated: Value(updated),
    );
  }

  factory StudyProgressRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudyProgressRow(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      planUpdated: serializer.fromJson<String>(json['planUpdated']),
      progress: serializer.fromJson<String>(json['progress']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'planUpdated': serializer.toJson<String>(planUpdated),
      'progress': serializer.toJson<String>(progress),
      'updated': serializer.toJson<String>(updated),
    };
  }

  StudyProgressRow copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? planUpdated,
    String? progress,
    String? updated,
  }) => StudyProgressRow(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    planUpdated: planUpdated ?? this.planUpdated,
    progress: progress ?? this.progress,
    updated: updated ?? this.updated,
  );
  StudyProgressRow copyWithCompanion(BridgeStudyProgressCompanion data) {
    return StudyProgressRow(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      planUpdated: data.planUpdated.present ? data.planUpdated.value : this.planUpdated,
      progress: data.progress.present ? data.progress.value : this.progress,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudyProgressRow(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('planUpdated: $planUpdated, ')
          ..write('progress: $progress, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, planUpdated, progress, updated);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudyProgressRow &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.planUpdated == this.planUpdated &&
          other.progress == this.progress &&
          other.updated == this.updated);
}

class BridgeStudyProgressCompanion extends UpdateCompanion<StudyProgressRow> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> planUpdated;
  final Value<String> progress;
  final Value<String> updated;
  final Value<int> rowid;
  const BridgeStudyProgressCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.planUpdated = const Value.absent(),
    this.progress = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BridgeStudyProgressCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.planUpdated = const Value.absent(),
    this.progress = const Value.absent(),
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       updated = Value(updated);
  static Insertable<StudyProgressRow> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? planUpdated,
    Expression<String>? progress,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (planUpdated != null) 'plan_updated': planUpdated,
      if (progress != null) 'progress': progress,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BridgeStudyProgressCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? planUpdated,
    Value<String>? progress,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return BridgeStudyProgressCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      planUpdated: planUpdated ?? this.planUpdated,
      progress: progress ?? this.progress,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (planUpdated.present) {
      map['plan_updated'] = Variable<String>(planUpdated.value);
    }
    if (progress.present) {
      map['progress'] = Variable<String>(progress.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BridgeStudyProgressCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('planUpdated: $planUpdated, ')
          ..write('progress: $progress, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BridgeWorkLogTable extends BridgeWorkLog with TableInfo<$BridgeWorkLogTable, WorkLogRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BridgeWorkLogTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _logMeta = const VerificationMeta('log');
  @override
  late final GeneratedColumn<String> log = GeneratedColumn<String>(
    'log',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedMeta = const VerificationMeta('updated');
  @override
  late final GeneratedColumn<String> updated = GeneratedColumn<String>(
    'updated',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, source, log, updated];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bridge_work_log';
  @override
  VerificationContext validateIntegrity(Insertable<WorkLogRow> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('source')) {
      context.handle(_sourceMeta, source.isAcceptableOrUnknown(data['source']!, _sourceMeta));
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('log')) {
      context.handle(_logMeta, log.isAcceptableOrUnknown(data['log']!, _logMeta));
    } else if (isInserting) {
      context.missing(_logMeta);
    }
    if (data.containsKey('updated')) {
      context.handle(_updatedMeta, updated.isAcceptableOrUnknown(data['updated']!, _updatedMeta));
    } else if (isInserting) {
      context.missing(_updatedMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  WorkLogRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WorkLogRow(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      source: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}source'])!,
      log: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}log'])!,
      updated: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}updated'])!,
    );
  }

  @override
  $BridgeWorkLogTable createAlias(String alias) {
    return $BridgeWorkLogTable(attachedDatabase, alias);
  }
}

class WorkLogRow extends DataClass implements Insertable<WorkLogRow> {
  final String id;
  final String hlc;
  final bool deleted;

  /// The app that wrote it, as its identity id (`sachiva`).
  final String source;

  /// The log, as work-log JSON (version 1), already pseudonymised and masked.
  final String log;

  /// When it was last written (UTC, ISO 8601). Tells the reader it changed.
  final String updated;
  const WorkLogRow({
    required this.id,
    required this.hlc,
    required this.deleted,
    required this.source,
    required this.log,
    required this.updated,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['source'] = Variable<String>(source);
    map['log'] = Variable<String>(log);
    map['updated'] = Variable<String>(updated);
    return map;
  }

  BridgeWorkLogCompanion toCompanion(bool nullToAbsent) {
    return BridgeWorkLogCompanion(
      id: Value(id),
      hlc: Value(hlc),
      deleted: Value(deleted),
      source: Value(source),
      log: Value(log),
      updated: Value(updated),
    );
  }

  factory WorkLogRow.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WorkLogRow(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      source: serializer.fromJson<String>(json['source']),
      log: serializer.fromJson<String>(json['log']),
      updated: serializer.fromJson<String>(json['updated']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'source': serializer.toJson<String>(source),
      'log': serializer.toJson<String>(log),
      'updated': serializer.toJson<String>(updated),
    };
  }

  WorkLogRow copyWith({
    String? id,
    String? hlc,
    bool? deleted,
    String? source,
    String? log,
    String? updated,
  }) => WorkLogRow(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    source: source ?? this.source,
    log: log ?? this.log,
    updated: updated ?? this.updated,
  );
  WorkLogRow copyWithCompanion(BridgeWorkLogCompanion data) {
    return WorkLogRow(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      source: data.source.present ? data.source.value : this.source,
      log: data.log.present ? data.log.value : this.log,
      updated: data.updated.present ? data.updated.value : this.updated,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WorkLogRow(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('source: $source, ')
          ..write('log: $log, ')
          ..write('updated: $updated')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, source, log, updated);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WorkLogRow &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.source == this.source &&
          other.log == this.log &&
          other.updated == this.updated);
}

class BridgeWorkLogCompanion extends UpdateCompanion<WorkLogRow> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> source;
  final Value<String> log;
  final Value<String> updated;
  final Value<int> rowid;
  const BridgeWorkLogCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.source = const Value.absent(),
    this.log = const Value.absent(),
    this.updated = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BridgeWorkLogCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String source,
    required String log,
    required String updated,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       source = Value(source),
       log = Value(log),
       updated = Value(updated);
  static Insertable<WorkLogRow> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? source,
    Expression<String>? log,
    Expression<String>? updated,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (source != null) 'source': source,
      if (log != null) 'log': log,
      if (updated != null) 'updated': updated,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BridgeWorkLogCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? source,
    Value<String>? log,
    Value<String>? updated,
    Value<int>? rowid,
  }) {
    return BridgeWorkLogCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      source: source ?? this.source,
      log: log ?? this.log,
      updated: updated ?? this.updated,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (log.present) {
      map['log'] = Variable<String>(log.value);
    }
    if (updated.present) {
      map['updated'] = Variable<String>(updated.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BridgeWorkLogCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('source: $source, ')
          ..write('log: $log, ')
          ..write('updated: $updated, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PrefsTable extends Prefs with TableInfo<$PrefsTable, Pref> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PrefsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hlcMeta = const VerificationMeta('hlc');
  @override
  late final GeneratedColumn<String> hlc = GeneratedColumn<String>(
    'hlc',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta('deleted');
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("deleted" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, hlc, deleted, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'prefs';
  @override
  VerificationContext validateIntegrity(Insertable<Pref> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('hlc')) {
      context.handle(_hlcMeta, hlc.isAcceptableOrUnknown(data['hlc']!, _hlcMeta));
    }
    if (data.containsKey('deleted')) {
      context.handle(_deletedMeta, deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta));
    }
    if (data.containsKey('value')) {
      context.handle(_valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Pref map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Pref(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      hlc: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}hlc'])!,
      deleted: attachedDatabase.typeMapping.read(DriftSqlType.bool, data['${effectivePrefix}deleted'])!,
      value: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  $PrefsTable createAlias(String alias) {
    return $PrefsTable(attachedDatabase, alias);
  }
}

class Pref extends DataClass implements Insertable<Pref> {
  final String id;
  final String hlc;
  final bool deleted;
  final String value;
  const Pref({required this.id, required this.hlc, required this.deleted, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['hlc'] = Variable<String>(hlc);
    map['deleted'] = Variable<bool>(deleted);
    map['value'] = Variable<String>(value);
    return map;
  }

  PrefsCompanion toCompanion(bool nullToAbsent) {
    return PrefsCompanion(id: Value(id), hlc: Value(hlc), deleted: Value(deleted), value: Value(value));
  }

  factory Pref.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Pref(
      id: serializer.fromJson<String>(json['id']),
      hlc: serializer.fromJson<String>(json['hlc']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'hlc': serializer.toJson<String>(hlc),
      'deleted': serializer.toJson<bool>(deleted),
      'value': serializer.toJson<String>(value),
    };
  }

  Pref copyWith({String? id, String? hlc, bool? deleted, String? value}) => Pref(
    id: id ?? this.id,
    hlc: hlc ?? this.hlc,
    deleted: deleted ?? this.deleted,
    value: value ?? this.value,
  );
  Pref copyWithCompanion(PrefsCompanion data) {
    return Pref(
      id: data.id.present ? data.id.value : this.id,
      hlc: data.hlc.present ? data.hlc.value : this.hlc,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Pref(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, hlc, deleted, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Pref &&
          other.id == this.id &&
          other.hlc == this.hlc &&
          other.deleted == this.deleted &&
          other.value == this.value);
}

class PrefsCompanion extends UpdateCompanion<Pref> {
  final Value<String> id;
  final Value<String> hlc;
  final Value<bool> deleted;
  final Value<String> value;
  final Value<int> rowid;
  const PrefsCompanion({
    this.id = const Value.absent(),
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PrefsCompanion.insert({
    required String id,
    this.hlc = const Value.absent(),
    this.deleted = const Value.absent(),
    required String value,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       value = Value(value);
  static Insertable<Pref> custom({
    Expression<String>? id,
    Expression<String>? hlc,
    Expression<bool>? deleted,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (hlc != null) 'hlc': hlc,
      if (deleted != null) 'deleted': deleted,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PrefsCompanion copyWith({
    Value<String>? id,
    Value<String>? hlc,
    Value<bool>? deleted,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return PrefsCompanion(
      id: id ?? this.id,
      hlc: hlc ?? this.hlc,
      deleted: deleted ?? this.deleted,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (hlc.present) {
      map['hlc'] = Variable<String>(hlc.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PrefsCompanion(')
          ..write('id: $id, ')
          ..write('hlc: $hlc, ')
          ..write('deleted: $deleted, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OutboxTable extends Outbox with TableInfo<$OutboxTable, OutboxItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _entityMeta = const VerificationMeta('entity');
  @override
  late final GeneratedColumn<String> entity = GeneratedColumn<String>(
    'entity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rowIdMeta = const VerificationMeta('rowId');
  @override
  late final GeneratedColumn<String> rowId = GeneratedColumn<String>(
    'row_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [entity, rowId, seq];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox';
  @override
  VerificationContext validateIntegrity(Insertable<OutboxItem> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('entity')) {
      context.handle(_entityMeta, entity.isAcceptableOrUnknown(data['entity']!, _entityMeta));
    } else if (isInserting) {
      context.missing(_entityMeta);
    }
    if (data.containsKey('row_id')) {
      context.handle(_rowIdMeta, rowId.isAcceptableOrUnknown(data['row_id']!, _rowIdMeta));
    } else if (isInserting) {
      context.missing(_rowIdMeta);
    }
    if (data.containsKey('seq')) {
      context.handle(_seqMeta, seq.isAcceptableOrUnknown(data['seq']!, _seqMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {entity, rowId};
  @override
  OutboxItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxItem(
      entity: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}entity'])!,
      rowId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}row_id'])!,
      seq: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}seq']),
    );
  }

  @override
  $OutboxTable createAlias(String alias) {
    return $OutboxTable(attachedDatabase, alias);
  }
}

class OutboxItem extends DataClass implements Insertable<OutboxItem> {
  final String entity;
  final String rowId;
  final int? seq;
  const OutboxItem({required this.entity, required this.rowId, this.seq});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['entity'] = Variable<String>(entity);
    map['row_id'] = Variable<String>(rowId);
    if (!nullToAbsent || seq != null) {
      map['seq'] = Variable<int>(seq);
    }
    return map;
  }

  OutboxCompanion toCompanion(bool nullToAbsent) {
    return OutboxCompanion(
      entity: Value(entity),
      rowId: Value(rowId),
      seq: seq == null && nullToAbsent ? const Value.absent() : Value(seq),
    );
  }

  factory OutboxItem.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxItem(
      entity: serializer.fromJson<String>(json['entity']),
      rowId: serializer.fromJson<String>(json['rowId']),
      seq: serializer.fromJson<int?>(json['seq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'entity': serializer.toJson<String>(entity),
      'rowId': serializer.toJson<String>(rowId),
      'seq': serializer.toJson<int?>(seq),
    };
  }

  OutboxItem copyWith({String? entity, String? rowId, Value<int?> seq = const Value.absent()}) => OutboxItem(
    entity: entity ?? this.entity,
    rowId: rowId ?? this.rowId,
    seq: seq.present ? seq.value : this.seq,
  );
  OutboxItem copyWithCompanion(OutboxCompanion data) {
    return OutboxItem(
      entity: data.entity.present ? data.entity.value : this.entity,
      rowId: data.rowId.present ? data.rowId.value : this.rowId,
      seq: data.seq.present ? data.seq.value : this.seq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxItem(')
          ..write('entity: $entity, ')
          ..write('rowId: $rowId, ')
          ..write('seq: $seq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(entity, rowId, seq);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxItem &&
          other.entity == this.entity &&
          other.rowId == this.rowId &&
          other.seq == this.seq);
}

class OutboxCompanion extends UpdateCompanion<OutboxItem> {
  final Value<String> entity;
  final Value<String> rowId;
  final Value<int?> seq;
  final Value<int> rowid;
  const OutboxCompanion({
    this.entity = const Value.absent(),
    this.rowId = const Value.absent(),
    this.seq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OutboxCompanion.insert({
    required String entity,
    required String rowId,
    this.seq = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : entity = Value(entity),
       rowId = Value(rowId);
  static Insertable<OutboxItem> custom({
    Expression<String>? entity,
    Expression<String>? rowId,
    Expression<int>? seq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (entity != null) 'entity': entity,
      if (rowId != null) 'row_id': rowId,
      if (seq != null) 'seq': seq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OutboxCompanion copyWith({
    Value<String>? entity,
    Value<String>? rowId,
    Value<int?>? seq,
    Value<int>? rowid,
  }) {
    return OutboxCompanion(
      entity: entity ?? this.entity,
      rowId: rowId ?? this.rowId,
      seq: seq ?? this.seq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (entity.present) {
      map['entity'] = Variable<String>(entity.value);
    }
    if (rowId.present) {
      map['row_id'] = Variable<String>(rowId.value);
    }
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxCompanion(')
          ..write('entity: $entity, ')
          ..write('rowId: $rowId, ')
          ..write('seq: $seq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncCursorsTable extends SyncCursors with TableInfo<$SyncCursorsTable, SyncCursor> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncCursorsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _deviceIdMeta = const VerificationMeta('deviceId');
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seqMeta = const VerificationMeta('seq');
  @override
  late final GeneratedColumn<int> seq = GeneratedColumn<int>(
    'seq',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [deviceId, seq];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_cursors';
  @override
  VerificationContext validateIntegrity(Insertable<SyncCursor> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('device_id')) {
      context.handle(_deviceIdMeta, deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta));
    } else if (isInserting) {
      context.missing(_deviceIdMeta);
    }
    if (data.containsKey('seq')) {
      context.handle(_seqMeta, seq.isAcceptableOrUnknown(data['seq']!, _seqMeta));
    } else if (isInserting) {
      context.missing(_seqMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {deviceId};
  @override
  SyncCursor map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncCursor(
      deviceId: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}device_id'])!,
      seq: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}seq'])!,
    );
  }

  @override
  $SyncCursorsTable createAlias(String alias) {
    return $SyncCursorsTable(attachedDatabase, alias);
  }
}

class SyncCursor extends DataClass implements Insertable<SyncCursor> {
  final String deviceId;
  final int seq;
  const SyncCursor({required this.deviceId, required this.seq});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['device_id'] = Variable<String>(deviceId);
    map['seq'] = Variable<int>(seq);
    return map;
  }

  SyncCursorsCompanion toCompanion(bool nullToAbsent) {
    return SyncCursorsCompanion(deviceId: Value(deviceId), seq: Value(seq));
  }

  factory SyncCursor.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncCursor(
      deviceId: serializer.fromJson<String>(json['deviceId']),
      seq: serializer.fromJson<int>(json['seq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'deviceId': serializer.toJson<String>(deviceId),
      'seq': serializer.toJson<int>(seq),
    };
  }

  SyncCursor copyWith({String? deviceId, int? seq}) =>
      SyncCursor(deviceId: deviceId ?? this.deviceId, seq: seq ?? this.seq);
  SyncCursor copyWithCompanion(SyncCursorsCompanion data) {
    return SyncCursor(
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      seq: data.seq.present ? data.seq.value : this.seq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncCursor(')
          ..write('deviceId: $deviceId, ')
          ..write('seq: $seq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(deviceId, seq);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncCursor && other.deviceId == this.deviceId && other.seq == this.seq);
}

class SyncCursorsCompanion extends UpdateCompanion<SyncCursor> {
  final Value<String> deviceId;
  final Value<int> seq;
  final Value<int> rowid;
  const SyncCursorsCompanion({
    this.deviceId = const Value.absent(),
    this.seq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncCursorsCompanion.insert({required String deviceId, required int seq, this.rowid = const Value.absent()})
    : deviceId = Value(deviceId),
      seq = Value(seq);
  static Insertable<SyncCursor> custom({
    Expression<String>? deviceId,
    Expression<int>? seq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (deviceId != null) 'device_id': deviceId,
      if (seq != null) 'seq': seq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncCursorsCompanion copyWith({Value<String>? deviceId, Value<int>? seq, Value<int>? rowid}) {
    return SyncCursorsCompanion(
      deviceId: deviceId ?? this.deviceId,
      seq: seq ?? this.seq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (seq.present) {
      map['seq'] = Variable<int>(seq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncCursorsCompanion(')
          ..write('deviceId: $deviceId, ')
          ..write('seq: $seq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSettingsTable extends LocalSettings with TableInfo<$LocalSettingsTable, LocalSetting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_settings';
  @override
  VerificationContext validateIntegrity(Insertable<LocalSetting> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(_keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(_valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  LocalSetting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSetting(
      key: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  $LocalSettingsTable createAlias(String alias) {
    return $LocalSettingsTable(attachedDatabase, alias);
  }
}

class LocalSetting extends DataClass implements Insertable<LocalSetting> {
  final String key;
  final String value;
  const LocalSetting({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  LocalSettingsCompanion toCompanion(bool nullToAbsent) {
    return LocalSettingsCompanion(key: Value(key), value: Value(value));
  }

  factory LocalSetting.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSetting(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  LocalSetting copyWith({String? key, String? value}) =>
      LocalSetting(key: key ?? this.key, value: value ?? this.value);
  LocalSetting copyWithCompanion(LocalSettingsCompanion data) {
    return LocalSetting(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSetting(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is LocalSetting && other.key == this.key && other.value == this.value);
}

class LocalSettingsCompanion extends UpdateCompanion<LocalSetting> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const LocalSettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<LocalSetting> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSettingsCompanion copyWith({Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return LocalSettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $LearnProgramsTable learnPrograms = $LearnProgramsTable(this);
  late final $LearnCoursesTable learnCourses = $LearnCoursesTable(this);
  late final $LearnTopicsTable learnTopics = $LearnTopicsTable(this);
  late final $LearnItemsTable learnItems = $LearnItemsTable(this);
  late final $LearnCriteriaTable learnCriteria = $LearnCriteriaTable(this);
  late final $LearnSessionsTable learnSessions = $LearnSessionsTable(this);
  late final $LearnAssessmentsTable learnAssessments = $LearnAssessmentsTable(this);
  late final $LearnSkillsTable learnSkills = $LearnSkillsTable(this);
  late final $LearnPortfolioTable learnPortfolio = $LearnPortfolioTable(this);
  late final $LearnNotesTable learnNotes = $LearnNotesTable(this);
  late final $LearnStoriesTable learnStories = $LearnStoriesTable(this);
  late final $LearnRoundsTable learnRounds = $LearnRoundsTable(this);
  late final $LearnJourneysTable learnJourneys = $LearnJourneysTable(this);
  late final $LearnFactSourcesTable learnFactSources = $LearnFactSourcesTable(this);
  late final $LearnFactsTable learnFacts = $LearnFactsTable(this);
  late final $LearnUnlocksTable learnUnlocks = $LearnUnlocksTable(this);
  late final $LearnCardsTable learnCards = $LearnCardsTable(this);
  late final $LearnReviewsTable learnReviews = $LearnReviewsTable(this);
  late final $BridgeStudyPlansTable bridgeStudyPlans = $BridgeStudyPlansTable(this);
  late final $BridgeStudyProgressTable bridgeStudyProgress = $BridgeStudyProgressTable(this);
  late final $BridgeWorkLogTable bridgeWorkLog = $BridgeWorkLogTable(this);
  late final $PrefsTable prefs = $PrefsTable(this);
  late final $OutboxTable outbox = $OutboxTable(this);
  late final $SyncCursorsTable syncCursors = $SyncCursorsTable(this);
  late final $LocalSettingsTable localSettings = $LocalSettingsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    learnPrograms,
    learnCourses,
    learnTopics,
    learnItems,
    learnCriteria,
    learnSessions,
    learnAssessments,
    learnSkills,
    learnPortfolio,
    learnNotes,
    learnStories,
    learnRounds,
    learnJourneys,
    learnFactSources,
    learnFacts,
    learnUnlocks,
    learnCards,
    learnReviews,
    bridgeStudyPlans,
    bridgeStudyProgress,
    bridgeWorkLog,
    prefs,
    outbox,
    syncCursors,
    localSettings,
  ];
}

typedef $$LearnProgramsTableCreateCompanionBuilder = LearnProgramsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String title,
  Value<String> goal,
  Value<String> status,
  required String started,
  Value<String?> target,
  Value<String> role,
  Value<int> rowid,
});
typedef $$LearnProgramsTableUpdateCompanionBuilder = LearnProgramsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> title,
  Value<String> goal,
  Value<String> status,
  Value<String> started,
  Value<String?> target,
  Value<String> role,
  Value<int> rowid,
});

class $$LearnProgramsTableFilterComposer extends Composer<_$AppDatabase, $LearnProgramsTable> {
  $$LearnProgramsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get goal =>
      $composableBuilder(column: $table.goal, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get started =>
      $composableBuilder(column: $table.started, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => ColumnFilters(column));
}

class $$LearnProgramsTableOrderingComposer extends Composer<_$AppDatabase, $LearnProgramsTable> {
  $$LearnProgramsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get goal =>
      $composableBuilder(column: $table.goal, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get started =>
      $composableBuilder(column: $table.started, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => ColumnOrderings(column));
}

class $$LearnProgramsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnProgramsTable> {
  $$LearnProgramsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get goal => $composableBuilder(column: $table.goal, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get started =>
      $composableBuilder(column: $table.started, builder: (column) => column);

  GeneratedColumn<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => column);

  GeneratedColumn<String> get role => $composableBuilder(column: $table.role, builder: (column) => column);
}

class $$LearnProgramsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnProgramsTable,
          Program,
          $$LearnProgramsTableFilterComposer,
          $$LearnProgramsTableOrderingComposer,
          $$LearnProgramsTableAnnotationComposer,
          $$LearnProgramsTableCreateCompanionBuilder,
          $$LearnProgramsTableUpdateCompanionBuilder,
          (Program, BaseReferences<_$AppDatabase, $LearnProgramsTable, Program>),
          Program,
          PrefetchHooks Function()
        > {
  $$LearnProgramsTableTableManager(_$AppDatabase db, $LearnProgramsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnProgramsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnProgramsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnProgramsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> goal = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> started = const Value.absent(),
                Value<String?> target = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnProgramsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                goal: goal,
                status: status,
                started: started,
                target: target,
                role: role,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String title,
                Value<String> goal = const Value.absent(),
                Value<String> status = const Value.absent(),
                required String started,
                Value<String?> target = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnProgramsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                goal: goal,
                status: status,
                started: started,
                target: target,
                role: role,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnProgramsTable, Program>(table),
                  BaseReferences<_$AppDatabase, $LearnProgramsTable, Program>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnProgramsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnProgramsTable,
      Program,
      $$LearnProgramsTableFilterComposer,
      $$LearnProgramsTableOrderingComposer,
      $$LearnProgramsTableAnnotationComposer,
      $$LearnProgramsTableCreateCompanionBuilder,
      $$LearnProgramsTableUpdateCompanionBuilder,
      (Program, BaseReferences<_$AppDatabase, $LearnProgramsTable, Program>),
      Program,
      PrefetchHooks Function()
    >;
typedef $$LearnCoursesTableCreateCompanionBuilder = LearnCoursesCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> programId,
  required String title,
  Value<String> provider,
  Value<String> url,
  Value<String> kind,
  Value<String> status,
  Value<int> hours,
  Value<String?> due,
  Value<String?> finished,
  required String added,
  Value<int> rowid,
});
typedef $$LearnCoursesTableUpdateCompanionBuilder = LearnCoursesCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> programId,
  Value<String> title,
  Value<String> provider,
  Value<String> url,
  Value<String> kind,
  Value<String> status,
  Value<int> hours,
  Value<String?> due,
  Value<String?> finished,
  Value<String> added,
  Value<int> rowid,
});

class $$LearnCoursesTableFilterComposer extends Composer<_$AppDatabase, $LearnCoursesTable> {
  $$LearnCoursesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get provider =>
      $composableBuilder(column: $table.provider, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get hours =>
      $composableBuilder(column: $table.hours, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get due =>
      $composableBuilder(column: $table.due, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get finished =>
      $composableBuilder(column: $table.finished, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get added =>
      $composableBuilder(column: $table.added, builder: (column) => ColumnFilters(column));
}

class $$LearnCoursesTableOrderingComposer extends Composer<_$AppDatabase, $LearnCoursesTable> {
  $$LearnCoursesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get provider =>
      $composableBuilder(column: $table.provider, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get hours =>
      $composableBuilder(column: $table.hours, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get due =>
      $composableBuilder(column: $table.due, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get finished =>
      $composableBuilder(column: $table.finished, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get added =>
      $composableBuilder(column: $table.added, builder: (column) => ColumnOrderings(column));
}

class $$LearnCoursesTableAnnotationComposer extends Composer<_$AppDatabase, $LearnCoursesTable> {
  $$LearnCoursesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get provider =>
      $composableBuilder(column: $table.provider, builder: (column) => column);

  GeneratedColumn<String> get url => $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get hours => $composableBuilder(column: $table.hours, builder: (column) => column);

  GeneratedColumn<String> get due => $composableBuilder(column: $table.due, builder: (column) => column);

  GeneratedColumn<String> get finished =>
      $composableBuilder(column: $table.finished, builder: (column) => column);

  GeneratedColumn<String> get added => $composableBuilder(column: $table.added, builder: (column) => column);
}

class $$LearnCoursesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnCoursesTable,
          Course,
          $$LearnCoursesTableFilterComposer,
          $$LearnCoursesTableOrderingComposer,
          $$LearnCoursesTableAnnotationComposer,
          $$LearnCoursesTableCreateCompanionBuilder,
          $$LearnCoursesTableUpdateCompanionBuilder,
          (Course, BaseReferences<_$AppDatabase, $LearnCoursesTable, Course>),
          Course,
          PrefetchHooks Function()
        > {
  $$LearnCoursesTableTableManager(_$AppDatabase db, $LearnCoursesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnCoursesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnCoursesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnCoursesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> programId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> provider = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> hours = const Value.absent(),
                Value<String?> due = const Value.absent(),
                Value<String?> finished = const Value.absent(),
                Value<String> added = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnCoursesCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                title: title,
                provider: provider,
                url: url,
                kind: kind,
                status: status,
                hours: hours,
                due: due,
                finished: finished,
                added: added,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> programId = const Value.absent(),
                required String title,
                Value<String> provider = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> hours = const Value.absent(),
                Value<String?> due = const Value.absent(),
                Value<String?> finished = const Value.absent(),
                required String added,
                Value<int> rowid = const Value.absent(),
              }) => LearnCoursesCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                title: title,
                provider: provider,
                url: url,
                kind: kind,
                status: status,
                hours: hours,
                due: due,
                finished: finished,
                added: added,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnCoursesTable, Course>(table),
                  BaseReferences<_$AppDatabase, $LearnCoursesTable, Course>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnCoursesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnCoursesTable,
      Course,
      $$LearnCoursesTableFilterComposer,
      $$LearnCoursesTableOrderingComposer,
      $$LearnCoursesTableAnnotationComposer,
      $$LearnCoursesTableCreateCompanionBuilder,
      $$LearnCoursesTableUpdateCompanionBuilder,
      (Course, BaseReferences<_$AppDatabase, $LearnCoursesTable, Course>),
      Course,
      PrefetchHooks Function()
    >;
typedef $$LearnTopicsTableCreateCompanionBuilder = LearnTopicsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String courseId,
  required String title,
  Value<int> minutes,
  Value<int> ord,
  Value<String?> done,
  Value<String> status,
  Value<String> noteId,
  Value<String> criteria,
  Value<String> tickNote,
  Value<int> rowid,
});
typedef $$LearnTopicsTableUpdateCompanionBuilder = LearnTopicsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> courseId,
  Value<String> title,
  Value<int> minutes,
  Value<int> ord,
  Value<String?> done,
  Value<String> status,
  Value<String> noteId,
  Value<String> criteria,
  Value<String> tickNote,
  Value<int> rowid,
});

class $$LearnTopicsTableFilterComposer extends Composer<_$AppDatabase, $LearnTopicsTable> {
  $$LearnTopicsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get minutes =>
      $composableBuilder(column: $table.minutes, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get done =>
      $composableBuilder(column: $table.done, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get noteId =>
      $composableBuilder(column: $table.noteId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get criteria =>
      $composableBuilder(column: $table.criteria, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tickNote =>
      $composableBuilder(column: $table.tickNote, builder: (column) => ColumnFilters(column));
}

class $$LearnTopicsTableOrderingComposer extends Composer<_$AppDatabase, $LearnTopicsTable> {
  $$LearnTopicsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get minutes =>
      $composableBuilder(column: $table.minutes, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get done =>
      $composableBuilder(column: $table.done, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get noteId =>
      $composableBuilder(column: $table.noteId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get criteria =>
      $composableBuilder(column: $table.criteria, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tickNote =>
      $composableBuilder(column: $table.tickNote, builder: (column) => ColumnOrderings(column));
}

class $$LearnTopicsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnTopicsTable> {
  $$LearnTopicsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<int> get minutes => $composableBuilder(column: $table.minutes, builder: (column) => column);

  GeneratedColumn<int> get ord => $composableBuilder(column: $table.ord, builder: (column) => column);

  GeneratedColumn<String> get done => $composableBuilder(column: $table.done, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get noteId =>
      $composableBuilder(column: $table.noteId, builder: (column) => column);

  GeneratedColumn<String> get criteria =>
      $composableBuilder(column: $table.criteria, builder: (column) => column);

  GeneratedColumn<String> get tickNote =>
      $composableBuilder(column: $table.tickNote, builder: (column) => column);
}

class $$LearnTopicsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnTopicsTable,
          Topic,
          $$LearnTopicsTableFilterComposer,
          $$LearnTopicsTableOrderingComposer,
          $$LearnTopicsTableAnnotationComposer,
          $$LearnTopicsTableCreateCompanionBuilder,
          $$LearnTopicsTableUpdateCompanionBuilder,
          (Topic, BaseReferences<_$AppDatabase, $LearnTopicsTable, Topic>),
          Topic,
          PrefetchHooks Function()
        > {
  $$LearnTopicsTableTableManager(_$AppDatabase db, $LearnTopicsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnTopicsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnTopicsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnTopicsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> courseId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<int> minutes = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<String?> done = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> noteId = const Value.absent(),
                Value<String> criteria = const Value.absent(),
                Value<String> tickNote = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnTopicsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                courseId: courseId,
                title: title,
                minutes: minutes,
                ord: ord,
                done: done,
                status: status,
                noteId: noteId,
                criteria: criteria,
                tickNote: tickNote,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String courseId,
                required String title,
                Value<int> minutes = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<String?> done = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> noteId = const Value.absent(),
                Value<String> criteria = const Value.absent(),
                Value<String> tickNote = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnTopicsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                courseId: courseId,
                title: title,
                minutes: minutes,
                ord: ord,
                done: done,
                status: status,
                noteId: noteId,
                criteria: criteria,
                tickNote: tickNote,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnTopicsTable, Topic>(table),
                  BaseReferences<_$AppDatabase, $LearnTopicsTable, Topic>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnTopicsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnTopicsTable,
      Topic,
      $$LearnTopicsTableFilterComposer,
      $$LearnTopicsTableOrderingComposer,
      $$LearnTopicsTableAnnotationComposer,
      $$LearnTopicsTableCreateCompanionBuilder,
      $$LearnTopicsTableUpdateCompanionBuilder,
      (Topic, BaseReferences<_$AppDatabase, $LearnTopicsTable, Topic>),
      Topic,
      PrefetchHooks Function()
    >;
typedef $$LearnItemsTableCreateCompanionBuilder = LearnItemsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String topicId,
  Value<String> type,
  required String title,
  Value<String> url,
  Value<String> source,
  Value<String> licence,
  Value<int> minutes,
  Value<bool> required,
  Value<int> ord,
  Value<String?> done,
  Value<String> stoppedAt,
  Value<String> takeaway,
  Value<String> evidence,
  Value<String> ref,
  Value<String> content,
  Value<String> retired,
  Value<int> rowid,
});
typedef $$LearnItemsTableUpdateCompanionBuilder = LearnItemsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> topicId,
  Value<String> type,
  Value<String> title,
  Value<String> url,
  Value<String> source,
  Value<String> licence,
  Value<int> minutes,
  Value<bool> required,
  Value<int> ord,
  Value<String?> done,
  Value<String> stoppedAt,
  Value<String> takeaway,
  Value<String> evidence,
  Value<String> ref,
  Value<String> content,
  Value<String> retired,
  Value<int> rowid,
});

class $$LearnItemsTableFilterComposer extends Composer<_$AppDatabase, $LearnItemsTable> {
  $$LearnItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get licence =>
      $composableBuilder(column: $table.licence, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get minutes =>
      $composableBuilder(column: $table.minutes, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get required =>
      $composableBuilder(column: $table.required, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get done =>
      $composableBuilder(column: $table.done, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get stoppedAt =>
      $composableBuilder(column: $table.stoppedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get takeaway =>
      $composableBuilder(column: $table.takeaway, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get evidence =>
      $composableBuilder(column: $table.evidence, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get retired =>
      $composableBuilder(column: $table.retired, builder: (column) => ColumnFilters(column));
}

class $$LearnItemsTableOrderingComposer extends Composer<_$AppDatabase, $LearnItemsTable> {
  $$LearnItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get licence =>
      $composableBuilder(column: $table.licence, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get minutes =>
      $composableBuilder(column: $table.minutes, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get required =>
      $composableBuilder(column: $table.required, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get done =>
      $composableBuilder(column: $table.done, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get stoppedAt =>
      $composableBuilder(column: $table.stoppedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get takeaway =>
      $composableBuilder(column: $table.takeaway, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get evidence =>
      $composableBuilder(column: $table.evidence, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get retired =>
      $composableBuilder(column: $table.retired, builder: (column) => ColumnOrderings(column));
}

class $$LearnItemsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnItemsTable> {
  $$LearnItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => column);

  GeneratedColumn<String> get type => $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get url => $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get licence =>
      $composableBuilder(column: $table.licence, builder: (column) => column);

  GeneratedColumn<int> get minutes => $composableBuilder(column: $table.minutes, builder: (column) => column);

  GeneratedColumn<bool> get required =>
      $composableBuilder(column: $table.required, builder: (column) => column);

  GeneratedColumn<int> get ord => $composableBuilder(column: $table.ord, builder: (column) => column);

  GeneratedColumn<String> get done => $composableBuilder(column: $table.done, builder: (column) => column);

  GeneratedColumn<String> get stoppedAt =>
      $composableBuilder(column: $table.stoppedAt, builder: (column) => column);

  GeneratedColumn<String> get takeaway =>
      $composableBuilder(column: $table.takeaway, builder: (column) => column);

  GeneratedColumn<String> get evidence =>
      $composableBuilder(column: $table.evidence, builder: (column) => column);

  GeneratedColumn<String> get ref => $composableBuilder(column: $table.ref, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get retired =>
      $composableBuilder(column: $table.retired, builder: (column) => column);
}

class $$LearnItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnItemsTable,
          StudyItem,
          $$LearnItemsTableFilterComposer,
          $$LearnItemsTableOrderingComposer,
          $$LearnItemsTableAnnotationComposer,
          $$LearnItemsTableCreateCompanionBuilder,
          $$LearnItemsTableUpdateCompanionBuilder,
          (StudyItem, BaseReferences<_$AppDatabase, $LearnItemsTable, StudyItem>),
          StudyItem,
          PrefetchHooks Function()
        > {
  $$LearnItemsTableTableManager(_$AppDatabase db, $LearnItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> topicId = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> licence = const Value.absent(),
                Value<int> minutes = const Value.absent(),
                Value<bool> required = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<String?> done = const Value.absent(),
                Value<String> stoppedAt = const Value.absent(),
                Value<String> takeaway = const Value.absent(),
                Value<String> evidence = const Value.absent(),
                Value<String> ref = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> retired = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnItemsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                topicId: topicId,
                type: type,
                title: title,
                url: url,
                source: source,
                licence: licence,
                minutes: minutes,
                required: required,
                ord: ord,
                done: done,
                stoppedAt: stoppedAt,
                takeaway: takeaway,
                evidence: evidence,
                ref: ref,
                content: content,
                retired: retired,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String topicId,
                Value<String> type = const Value.absent(),
                required String title,
                Value<String> url = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> licence = const Value.absent(),
                Value<int> minutes = const Value.absent(),
                Value<bool> required = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<String?> done = const Value.absent(),
                Value<String> stoppedAt = const Value.absent(),
                Value<String> takeaway = const Value.absent(),
                Value<String> evidence = const Value.absent(),
                Value<String> ref = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> retired = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnItemsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                topicId: topicId,
                type: type,
                title: title,
                url: url,
                source: source,
                licence: licence,
                minutes: minutes,
                required: required,
                ord: ord,
                done: done,
                stoppedAt: stoppedAt,
                takeaway: takeaway,
                evidence: evidence,
                ref: ref,
                content: content,
                retired: retired,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnItemsTable, StudyItem>(table),
                  BaseReferences<_$AppDatabase, $LearnItemsTable, StudyItem>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnItemsTable,
      StudyItem,
      $$LearnItemsTableFilterComposer,
      $$LearnItemsTableOrderingComposer,
      $$LearnItemsTableAnnotationComposer,
      $$LearnItemsTableCreateCompanionBuilder,
      $$LearnItemsTableUpdateCompanionBuilder,
      (StudyItem, BaseReferences<_$AppDatabase, $LearnItemsTable, StudyItem>),
      StudyItem,
      PrefetchHooks Function()
    >;
typedef $$LearnCriteriaTableCreateCompanionBuilder = LearnCriteriaCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String programId,
  required String ref,
  required String body,
  Value<bool> essential,
  Value<String> kind,
  Value<String> source,
  Value<bool?> shown,
  Value<int> ord,
  Value<int> rowid,
});
typedef $$LearnCriteriaTableUpdateCompanionBuilder = LearnCriteriaCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> programId,
  Value<String> ref,
  Value<String> body,
  Value<bool> essential,
  Value<String> kind,
  Value<String> source,
  Value<bool?> shown,
  Value<int> ord,
  Value<int> rowid,
});

class $$LearnCriteriaTableFilterComposer extends Composer<_$AppDatabase, $LearnCriteriaTable> {
  $$LearnCriteriaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get essential =>
      $composableBuilder(column: $table.essential, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get shown =>
      $composableBuilder(column: $table.shown, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => ColumnFilters(column));
}

class $$LearnCriteriaTableOrderingComposer extends Composer<_$AppDatabase, $LearnCriteriaTable> {
  $$LearnCriteriaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get essential =>
      $composableBuilder(column: $table.essential, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get shown =>
      $composableBuilder(column: $table.shown, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get ord =>
      $composableBuilder(column: $table.ord, builder: (column) => ColumnOrderings(column));
}

class $$LearnCriteriaTableAnnotationComposer extends Composer<_$AppDatabase, $LearnCriteriaTable> {
  $$LearnCriteriaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => column);

  GeneratedColumn<String> get ref => $composableBuilder(column: $table.ref, builder: (column) => column);

  GeneratedColumn<String> get body => $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<bool> get essential =>
      $composableBuilder(column: $table.essential, builder: (column) => column);

  GeneratedColumn<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<bool> get shown => $composableBuilder(column: $table.shown, builder: (column) => column);

  GeneratedColumn<int> get ord => $composableBuilder(column: $table.ord, builder: (column) => column);
}

class $$LearnCriteriaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnCriteriaTable,
          Criterion,
          $$LearnCriteriaTableFilterComposer,
          $$LearnCriteriaTableOrderingComposer,
          $$LearnCriteriaTableAnnotationComposer,
          $$LearnCriteriaTableCreateCompanionBuilder,
          $$LearnCriteriaTableUpdateCompanionBuilder,
          (Criterion, BaseReferences<_$AppDatabase, $LearnCriteriaTable, Criterion>),
          Criterion,
          PrefetchHooks Function()
        > {
  $$LearnCriteriaTableTableManager(_$AppDatabase db, $LearnCriteriaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnCriteriaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnCriteriaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnCriteriaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> programId = const Value.absent(),
                Value<String> ref = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<bool> essential = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<bool?> shown = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnCriteriaCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                ref: ref,
                body: body,
                essential: essential,
                kind: kind,
                source: source,
                shown: shown,
                ord: ord,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String programId,
                required String ref,
                required String body,
                Value<bool> essential = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<bool?> shown = const Value.absent(),
                Value<int> ord = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnCriteriaCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                ref: ref,
                body: body,
                essential: essential,
                kind: kind,
                source: source,
                shown: shown,
                ord: ord,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnCriteriaTable, Criterion>(table),
                  BaseReferences<_$AppDatabase, $LearnCriteriaTable, Criterion>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnCriteriaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnCriteriaTable,
      Criterion,
      $$LearnCriteriaTableFilterComposer,
      $$LearnCriteriaTableOrderingComposer,
      $$LearnCriteriaTableAnnotationComposer,
      $$LearnCriteriaTableCreateCompanionBuilder,
      $$LearnCriteriaTableUpdateCompanionBuilder,
      (Criterion, BaseReferences<_$AppDatabase, $LearnCriteriaTable, Criterion>),
      Criterion,
      PrefetchHooks Function()
    >;
typedef $$LearnSessionsTableCreateCompanionBuilder = LearnSessionsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> courseId,
  Value<String?> topicId,
  required String day,
  required int minutes,
  Value<String> note,
  Value<int> rowid,
});
typedef $$LearnSessionsTableUpdateCompanionBuilder = LearnSessionsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> courseId,
  Value<String?> topicId,
  Value<String> day,
  Value<int> minutes,
  Value<String> note,
  Value<int> rowid,
});

class $$LearnSessionsTableFilterComposer extends Composer<_$AppDatabase, $LearnSessionsTable> {
  $$LearnSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get minutes =>
      $composableBuilder(column: $table.minutes, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => ColumnFilters(column));
}

class $$LearnSessionsTableOrderingComposer extends Composer<_$AppDatabase, $LearnSessionsTable> {
  $$LearnSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get minutes =>
      $composableBuilder(column: $table.minutes, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => ColumnOrderings(column));
}

class $$LearnSessionsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnSessionsTable> {
  $$LearnSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => column);

  GeneratedColumn<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => column);

  GeneratedColumn<String> get day => $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<int> get minutes => $composableBuilder(column: $table.minutes, builder: (column) => column);

  GeneratedColumn<String> get note => $composableBuilder(column: $table.note, builder: (column) => column);
}

class $$LearnSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnSessionsTable,
          StudySession,
          $$LearnSessionsTableFilterComposer,
          $$LearnSessionsTableOrderingComposer,
          $$LearnSessionsTableAnnotationComposer,
          $$LearnSessionsTableCreateCompanionBuilder,
          $$LearnSessionsTableUpdateCompanionBuilder,
          (StudySession, BaseReferences<_$AppDatabase, $LearnSessionsTable, StudySession>),
          StudySession,
          PrefetchHooks Function()
        > {
  $$LearnSessionsTableTableManager(_$AppDatabase db, $LearnSessionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> courseId = const Value.absent(),
                Value<String?> topicId = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<int> minutes = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnSessionsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                courseId: courseId,
                topicId: topicId,
                day: day,
                minutes: minutes,
                note: note,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> courseId = const Value.absent(),
                Value<String?> topicId = const Value.absent(),
                required String day,
                required int minutes,
                Value<String> note = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnSessionsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                courseId: courseId,
                topicId: topicId,
                day: day,
                minutes: minutes,
                note: note,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnSessionsTable, StudySession>(table),
                  BaseReferences<_$AppDatabase, $LearnSessionsTable, StudySession>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnSessionsTable,
      StudySession,
      $$LearnSessionsTableFilterComposer,
      $$LearnSessionsTableOrderingComposer,
      $$LearnSessionsTableAnnotationComposer,
      $$LearnSessionsTableCreateCompanionBuilder,
      $$LearnSessionsTableUpdateCompanionBuilder,
      (StudySession, BaseReferences<_$AppDatabase, $LearnSessionsTable, StudySession>),
      StudySession,
      PrefetchHooks Function()
    >;
typedef $$LearnAssessmentsTableCreateCompanionBuilder = LearnAssessmentsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> courseId,
  Value<String?> topicId,
  required String title,
  required String day,
  required double score,
  Value<double> max,
  Value<String?> itemId,
  Value<String> detail,
  Value<int> rowid,
});
typedef $$LearnAssessmentsTableUpdateCompanionBuilder = LearnAssessmentsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> courseId,
  Value<String?> topicId,
  Value<String> title,
  Value<String> day,
  Value<double> score,
  Value<double> max,
  Value<String?> itemId,
  Value<String> detail,
  Value<int> rowid,
});

class $$LearnAssessmentsTableFilterComposer extends Composer<_$AppDatabase, $LearnAssessmentsTable> {
  $$LearnAssessmentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get score =>
      $composableBuilder(column: $table.score, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get max =>
      $composableBuilder(column: $table.max, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get itemId =>
      $composableBuilder(column: $table.itemId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get detail =>
      $composableBuilder(column: $table.detail, builder: (column) => ColumnFilters(column));
}

class $$LearnAssessmentsTableOrderingComposer extends Composer<_$AppDatabase, $LearnAssessmentsTable> {
  $$LearnAssessmentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get score =>
      $composableBuilder(column: $table.score, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get max =>
      $composableBuilder(column: $table.max, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get itemId =>
      $composableBuilder(column: $table.itemId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get detail =>
      $composableBuilder(column: $table.detail, builder: (column) => ColumnOrderings(column));
}

class $$LearnAssessmentsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnAssessmentsTable> {
  $$LearnAssessmentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => column);

  GeneratedColumn<String> get topicId =>
      $composableBuilder(column: $table.topicId, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get day => $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<double> get score => $composableBuilder(column: $table.score, builder: (column) => column);

  GeneratedColumn<double> get max => $composableBuilder(column: $table.max, builder: (column) => column);

  GeneratedColumn<String> get itemId =>
      $composableBuilder(column: $table.itemId, builder: (column) => column);

  GeneratedColumn<String> get detail =>
      $composableBuilder(column: $table.detail, builder: (column) => column);
}

class $$LearnAssessmentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnAssessmentsTable,
          Assessment,
          $$LearnAssessmentsTableFilterComposer,
          $$LearnAssessmentsTableOrderingComposer,
          $$LearnAssessmentsTableAnnotationComposer,
          $$LearnAssessmentsTableCreateCompanionBuilder,
          $$LearnAssessmentsTableUpdateCompanionBuilder,
          (Assessment, BaseReferences<_$AppDatabase, $LearnAssessmentsTable, Assessment>),
          Assessment,
          PrefetchHooks Function()
        > {
  $$LearnAssessmentsTableTableManager(_$AppDatabase db, $LearnAssessmentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnAssessmentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnAssessmentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LearnAssessmentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> courseId = const Value.absent(),
                Value<String?> topicId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<double> score = const Value.absent(),
                Value<double> max = const Value.absent(),
                Value<String?> itemId = const Value.absent(),
                Value<String> detail = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnAssessmentsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                courseId: courseId,
                topicId: topicId,
                title: title,
                day: day,
                score: score,
                max: max,
                itemId: itemId,
                detail: detail,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> courseId = const Value.absent(),
                Value<String?> topicId = const Value.absent(),
                required String title,
                required String day,
                required double score,
                Value<double> max = const Value.absent(),
                Value<String?> itemId = const Value.absent(),
                Value<String> detail = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnAssessmentsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                courseId: courseId,
                topicId: topicId,
                title: title,
                day: day,
                score: score,
                max: max,
                itemId: itemId,
                detail: detail,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnAssessmentsTable, Assessment>(table),
                  BaseReferences<_$AppDatabase, $LearnAssessmentsTable, Assessment>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnAssessmentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnAssessmentsTable,
      Assessment,
      $$LearnAssessmentsTableFilterComposer,
      $$LearnAssessmentsTableOrderingComposer,
      $$LearnAssessmentsTableAnnotationComposer,
      $$LearnAssessmentsTableCreateCompanionBuilder,
      $$LearnAssessmentsTableUpdateCompanionBuilder,
      (Assessment, BaseReferences<_$AppDatabase, $LearnAssessmentsTable, Assessment>),
      Assessment,
      PrefetchHooks Function()
    >;
typedef $$LearnSkillsTableCreateCompanionBuilder = LearnSkillsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String name,
  Value<String> category,
  Value<int> level,
  Value<int> target,
  required String updated,
  Value<int> rowid,
});
typedef $$LearnSkillsTableUpdateCompanionBuilder = LearnSkillsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> name,
  Value<String> category,
  Value<int> level,
  Value<int> target,
  Value<String> updated,
  Value<int> rowid,
});

class $$LearnSkillsTableFilterComposer extends Composer<_$AppDatabase, $LearnSkillsTable> {
  $$LearnSkillsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get level =>
      $composableBuilder(column: $table.level, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get target =>
      $composableBuilder(column: $table.target, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$LearnSkillsTableOrderingComposer extends Composer<_$AppDatabase, $LearnSkillsTable> {
  $$LearnSkillsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get level =>
      $composableBuilder(column: $table.level, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get target =>
      $composableBuilder(column: $table.target, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$LearnSkillsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnSkillsTable> {
  $$LearnSkillsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get name => $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<int> get level => $composableBuilder(column: $table.level, builder: (column) => column);

  GeneratedColumn<int> get target => $composableBuilder(column: $table.target, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$LearnSkillsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnSkillsTable,
          Skill,
          $$LearnSkillsTableFilterComposer,
          $$LearnSkillsTableOrderingComposer,
          $$LearnSkillsTableAnnotationComposer,
          $$LearnSkillsTableCreateCompanionBuilder,
          $$LearnSkillsTableUpdateCompanionBuilder,
          (Skill, BaseReferences<_$AppDatabase, $LearnSkillsTable, Skill>),
          Skill,
          PrefetchHooks Function()
        > {
  $$LearnSkillsTableTableManager(_$AppDatabase db, $LearnSkillsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnSkillsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnSkillsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnSkillsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<int> level = const Value.absent(),
                Value<int> target = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnSkillsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                name: name,
                category: category,
                level: level,
                target: target,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String name,
                Value<String> category = const Value.absent(),
                Value<int> level = const Value.absent(),
                Value<int> target = const Value.absent(),
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => LearnSkillsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                name: name,
                category: category,
                level: level,
                target: target,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnSkillsTable, Skill>(table),
                  BaseReferences<_$AppDatabase, $LearnSkillsTable, Skill>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnSkillsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnSkillsTable,
      Skill,
      $$LearnSkillsTableFilterComposer,
      $$LearnSkillsTableOrderingComposer,
      $$LearnSkillsTableAnnotationComposer,
      $$LearnSkillsTableCreateCompanionBuilder,
      $$LearnSkillsTableUpdateCompanionBuilder,
      (Skill, BaseReferences<_$AppDatabase, $LearnSkillsTable, Skill>),
      Skill,
      PrefetchHooks Function()
    >;
typedef $$LearnPortfolioTableCreateCompanionBuilder = LearnPortfolioCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String title,
  Value<String> kind,
  Value<String> url,
  required String day,
  Value<String> skills,
  Value<String> summary,
  Value<int> rowid,
});
typedef $$LearnPortfolioTableUpdateCompanionBuilder = LearnPortfolioCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> title,
  Value<String> kind,
  Value<String> url,
  Value<String> day,
  Value<String> skills,
  Value<String> summary,
  Value<int> rowid,
});

class $$LearnPortfolioTableFilterComposer extends Composer<_$AppDatabase, $LearnPortfolioTable> {
  $$LearnPortfolioTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get skills =>
      $composableBuilder(column: $table.skills, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => ColumnFilters(column));
}

class $$LearnPortfolioTableOrderingComposer extends Composer<_$AppDatabase, $LearnPortfolioTable> {
  $$LearnPortfolioTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get skills =>
      $composableBuilder(column: $table.skills, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => ColumnOrderings(column));
}

class $$LearnPortfolioTableAnnotationComposer extends Composer<_$AppDatabase, $LearnPortfolioTable> {
  $$LearnPortfolioTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get url => $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get day => $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get skills =>
      $composableBuilder(column: $table.skills, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);
}

class $$LearnPortfolioTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnPortfolioTable,
          PortfolioItem,
          $$LearnPortfolioTableFilterComposer,
          $$LearnPortfolioTableOrderingComposer,
          $$LearnPortfolioTableAnnotationComposer,
          $$LearnPortfolioTableCreateCompanionBuilder,
          $$LearnPortfolioTableUpdateCompanionBuilder,
          (PortfolioItem, BaseReferences<_$AppDatabase, $LearnPortfolioTable, PortfolioItem>),
          PortfolioItem,
          PrefetchHooks Function()
        > {
  $$LearnPortfolioTableTableManager(_$AppDatabase db, $LearnPortfolioTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnPortfolioTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnPortfolioTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnPortfolioTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<String> skills = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnPortfolioCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                kind: kind,
                url: url,
                day: day,
                skills: skills,
                summary: summary,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String title,
                Value<String> kind = const Value.absent(),
                Value<String> url = const Value.absent(),
                required String day,
                Value<String> skills = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnPortfolioCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                kind: kind,
                url: url,
                day: day,
                skills: skills,
                summary: summary,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnPortfolioTable, PortfolioItem>(table),
                  BaseReferences<_$AppDatabase, $LearnPortfolioTable, PortfolioItem>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnPortfolioTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnPortfolioTable,
      PortfolioItem,
      $$LearnPortfolioTableFilterComposer,
      $$LearnPortfolioTableOrderingComposer,
      $$LearnPortfolioTableAnnotationComposer,
      $$LearnPortfolioTableCreateCompanionBuilder,
      $$LearnPortfolioTableUpdateCompanionBuilder,
      (PortfolioItem, BaseReferences<_$AppDatabase, $LearnPortfolioTable, PortfolioItem>),
      PortfolioItem,
      PrefetchHooks Function()
    >;
typedef $$LearnNotesTableCreateCompanionBuilder = LearnNotesCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String title,
  Value<String> body,
  Value<String> tags,
  required String created,
  required String updated,
  Value<int> rowid,
});
typedef $$LearnNotesTableUpdateCompanionBuilder = LearnNotesCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> title,
  Value<String> body,
  Value<String> tags,
  Value<String> created,
  Value<String> updated,
  Value<int> rowid,
});

class $$LearnNotesTableFilterComposer extends Composer<_$AppDatabase, $LearnNotesTable> {
  $$LearnNotesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$LearnNotesTableOrderingComposer extends Composer<_$AppDatabase, $LearnNotesTable> {
  $$LearnNotesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$LearnNotesTableAnnotationComposer extends Composer<_$AppDatabase, $LearnNotesTable> {
  $$LearnNotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get body => $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get tags => $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$LearnNotesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnNotesTable,
          Note,
          $$LearnNotesTableFilterComposer,
          $$LearnNotesTableOrderingComposer,
          $$LearnNotesTableAnnotationComposer,
          $$LearnNotesTableCreateCompanionBuilder,
          $$LearnNotesTableUpdateCompanionBuilder,
          (Note, BaseReferences<_$AppDatabase, $LearnNotesTable, Note>),
          Note,
          PrefetchHooks Function()
        > {
  $$LearnNotesTableTableManager(_$AppDatabase db, $LearnNotesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnNotesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnNotesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnNotesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String> created = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnNotesCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                body: body,
                tags: tags,
                created: created,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String title,
                Value<String> body = const Value.absent(),
                Value<String> tags = const Value.absent(),
                required String created,
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => LearnNotesCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                body: body,
                tags: tags,
                created: created,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnNotesTable, Note>(table),
                  BaseReferences<_$AppDatabase, $LearnNotesTable, Note>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnNotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnNotesTable,
      Note,
      $$LearnNotesTableFilterComposer,
      $$LearnNotesTableOrderingComposer,
      $$LearnNotesTableAnnotationComposer,
      $$LearnNotesTableCreateCompanionBuilder,
      $$LearnNotesTableUpdateCompanionBuilder,
      (Note, BaseReferences<_$AppDatabase, $LearnNotesTable, Note>),
      Note,
      PrefetchHooks Function()
    >;
typedef $$LearnStoriesTableCreateCompanionBuilder = LearnStoriesCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String title,
  Value<String> situation,
  Value<String> task,
  Value<String> action,
  Value<String> result,
  Value<String> criteria,
  Value<String> drills,
  Value<String> ref,
  required String created,
  required String updated,
  Value<int> rowid,
});
typedef $$LearnStoriesTableUpdateCompanionBuilder = LearnStoriesCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> title,
  Value<String> situation,
  Value<String> task,
  Value<String> action,
  Value<String> result,
  Value<String> criteria,
  Value<String> drills,
  Value<String> ref,
  Value<String> created,
  Value<String> updated,
  Value<int> rowid,
});

class $$LearnStoriesTableFilterComposer extends Composer<_$AppDatabase, $LearnStoriesTable> {
  $$LearnStoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get situation =>
      $composableBuilder(column: $table.situation, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get task =>
      $composableBuilder(column: $table.task, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get result =>
      $composableBuilder(column: $table.result, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get criteria =>
      $composableBuilder(column: $table.criteria, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get drills =>
      $composableBuilder(column: $table.drills, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$LearnStoriesTableOrderingComposer extends Composer<_$AppDatabase, $LearnStoriesTable> {
  $$LearnStoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get situation =>
      $composableBuilder(column: $table.situation, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get task =>
      $composableBuilder(column: $table.task, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get result =>
      $composableBuilder(column: $table.result, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get criteria =>
      $composableBuilder(column: $table.criteria, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get drills =>
      $composableBuilder(column: $table.drills, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$LearnStoriesTableAnnotationComposer extends Composer<_$AppDatabase, $LearnStoriesTable> {
  $$LearnStoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get situation =>
      $composableBuilder(column: $table.situation, builder: (column) => column);

  GeneratedColumn<String> get task => $composableBuilder(column: $table.task, builder: (column) => column);

  GeneratedColumn<String> get action =>
      $composableBuilder(column: $table.action, builder: (column) => column);

  GeneratedColumn<String> get result =>
      $composableBuilder(column: $table.result, builder: (column) => column);

  GeneratedColumn<String> get criteria =>
      $composableBuilder(column: $table.criteria, builder: (column) => column);

  GeneratedColumn<String> get drills =>
      $composableBuilder(column: $table.drills, builder: (column) => column);

  GeneratedColumn<String> get ref => $composableBuilder(column: $table.ref, builder: (column) => column);

  GeneratedColumn<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$LearnStoriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnStoriesTable,
          StoryRow,
          $$LearnStoriesTableFilterComposer,
          $$LearnStoriesTableOrderingComposer,
          $$LearnStoriesTableAnnotationComposer,
          $$LearnStoriesTableCreateCompanionBuilder,
          $$LearnStoriesTableUpdateCompanionBuilder,
          (StoryRow, BaseReferences<_$AppDatabase, $LearnStoriesTable, StoryRow>),
          StoryRow,
          PrefetchHooks Function()
        > {
  $$LearnStoriesTableTableManager(_$AppDatabase db, $LearnStoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnStoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnStoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnStoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> situation = const Value.absent(),
                Value<String> task = const Value.absent(),
                Value<String> action = const Value.absent(),
                Value<String> result = const Value.absent(),
                Value<String> criteria = const Value.absent(),
                Value<String> drills = const Value.absent(),
                Value<String> ref = const Value.absent(),
                Value<String> created = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnStoriesCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                situation: situation,
                task: task,
                action: action,
                result: result,
                criteria: criteria,
                drills: drills,
                ref: ref,
                created: created,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String title,
                Value<String> situation = const Value.absent(),
                Value<String> task = const Value.absent(),
                Value<String> action = const Value.absent(),
                Value<String> result = const Value.absent(),
                Value<String> criteria = const Value.absent(),
                Value<String> drills = const Value.absent(),
                Value<String> ref = const Value.absent(),
                required String created,
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => LearnStoriesCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                title: title,
                situation: situation,
                task: task,
                action: action,
                result: result,
                criteria: criteria,
                drills: drills,
                ref: ref,
                created: created,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnStoriesTable, StoryRow>(table),
                  BaseReferences<_$AppDatabase, $LearnStoriesTable, StoryRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnStoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnStoriesTable,
      StoryRow,
      $$LearnStoriesTableFilterComposer,
      $$LearnStoriesTableOrderingComposer,
      $$LearnStoriesTableAnnotationComposer,
      $$LearnStoriesTableCreateCompanionBuilder,
      $$LearnStoriesTableUpdateCompanionBuilder,
      (StoryRow, BaseReferences<_$AppDatabase, $LearnStoriesTable, StoryRow>),
      StoryRow,
      PrefetchHooks Function()
    >;
typedef $$LearnRoundsTableCreateCompanionBuilder = LearnRoundsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> programId,
  required String title,
  required String day,
  Value<String> framework,
  Value<String> settings,
  required String questions,
  Value<String> answers,
  Value<String> scoring,
  Value<String?> finished,
  Value<int> rowid,
});
typedef $$LearnRoundsTableUpdateCompanionBuilder = LearnRoundsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String?> programId,
  Value<String> title,
  Value<String> day,
  Value<String> framework,
  Value<String> settings,
  Value<String> questions,
  Value<String> answers,
  Value<String> scoring,
  Value<String?> finished,
  Value<int> rowid,
});

class $$LearnRoundsTableFilterComposer extends Composer<_$AppDatabase, $LearnRoundsTable> {
  $$LearnRoundsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get framework =>
      $composableBuilder(column: $table.framework, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get settings =>
      $composableBuilder(column: $table.settings, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get questions =>
      $composableBuilder(column: $table.questions, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get answers =>
      $composableBuilder(column: $table.answers, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get scoring =>
      $composableBuilder(column: $table.scoring, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get finished =>
      $composableBuilder(column: $table.finished, builder: (column) => ColumnFilters(column));
}

class $$LearnRoundsTableOrderingComposer extends Composer<_$AppDatabase, $LearnRoundsTable> {
  $$LearnRoundsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get framework =>
      $composableBuilder(column: $table.framework, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get settings =>
      $composableBuilder(column: $table.settings, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get questions =>
      $composableBuilder(column: $table.questions, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get answers =>
      $composableBuilder(column: $table.answers, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get scoring =>
      $composableBuilder(column: $table.scoring, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get finished =>
      $composableBuilder(column: $table.finished, builder: (column) => ColumnOrderings(column));
}

class $$LearnRoundsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnRoundsTable> {
  $$LearnRoundsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get day => $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<String> get framework =>
      $composableBuilder(column: $table.framework, builder: (column) => column);

  GeneratedColumn<String> get settings =>
      $composableBuilder(column: $table.settings, builder: (column) => column);

  GeneratedColumn<String> get questions =>
      $composableBuilder(column: $table.questions, builder: (column) => column);

  GeneratedColumn<String> get answers =>
      $composableBuilder(column: $table.answers, builder: (column) => column);

  GeneratedColumn<String> get scoring =>
      $composableBuilder(column: $table.scoring, builder: (column) => column);

  GeneratedColumn<String> get finished =>
      $composableBuilder(column: $table.finished, builder: (column) => column);
}

class $$LearnRoundsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnRoundsTable,
          RoundRow,
          $$LearnRoundsTableFilterComposer,
          $$LearnRoundsTableOrderingComposer,
          $$LearnRoundsTableAnnotationComposer,
          $$LearnRoundsTableCreateCompanionBuilder,
          $$LearnRoundsTableUpdateCompanionBuilder,
          (RoundRow, BaseReferences<_$AppDatabase, $LearnRoundsTable, RoundRow>),
          RoundRow,
          PrefetchHooks Function()
        > {
  $$LearnRoundsTableTableManager(_$AppDatabase db, $LearnRoundsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnRoundsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnRoundsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnRoundsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> programId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<String> framework = const Value.absent(),
                Value<String> settings = const Value.absent(),
                Value<String> questions = const Value.absent(),
                Value<String> answers = const Value.absent(),
                Value<String> scoring = const Value.absent(),
                Value<String?> finished = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnRoundsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                title: title,
                day: day,
                framework: framework,
                settings: settings,
                questions: questions,
                answers: answers,
                scoring: scoring,
                finished: finished,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String?> programId = const Value.absent(),
                required String title,
                required String day,
                Value<String> framework = const Value.absent(),
                Value<String> settings = const Value.absent(),
                required String questions,
                Value<String> answers = const Value.absent(),
                Value<String> scoring = const Value.absent(),
                Value<String?> finished = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnRoundsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                title: title,
                day: day,
                framework: framework,
                settings: settings,
                questions: questions,
                answers: answers,
                scoring: scoring,
                finished: finished,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnRoundsTable, RoundRow>(table),
                  BaseReferences<_$AppDatabase, $LearnRoundsTable, RoundRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnRoundsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnRoundsTable,
      RoundRow,
      $$LearnRoundsTableFilterComposer,
      $$LearnRoundsTableOrderingComposer,
      $$LearnRoundsTableAnnotationComposer,
      $$LearnRoundsTableCreateCompanionBuilder,
      $$LearnRoundsTableUpdateCompanionBuilder,
      (RoundRow, BaseReferences<_$AppDatabase, $LearnRoundsTable, RoundRow>),
      RoundRow,
      PrefetchHooks Function()
    >;
typedef $$LearnJourneysTableCreateCompanionBuilder = LearnJourneysCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String programId,
  required String journey,
  Value<String> stage,
  Value<String> progress,
  required String updated,
  Value<int> rowid,
});
typedef $$LearnJourneysTableUpdateCompanionBuilder = LearnJourneysCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> programId,
  Value<String> journey,
  Value<String> stage,
  Value<String> progress,
  Value<String> updated,
  Value<int> rowid,
});

class $$LearnJourneysTableFilterComposer extends Composer<_$AppDatabase, $LearnJourneysTable> {
  $$LearnJourneysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get journey =>
      $composableBuilder(column: $table.journey, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get stage =>
      $composableBuilder(column: $table.stage, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$LearnJourneysTableOrderingComposer extends Composer<_$AppDatabase, $LearnJourneysTable> {
  $$LearnJourneysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get journey =>
      $composableBuilder(column: $table.journey, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get stage =>
      $composableBuilder(column: $table.stage, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$LearnJourneysTableAnnotationComposer extends Composer<_$AppDatabase, $LearnJourneysTable> {
  $$LearnJourneysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => column);

  GeneratedColumn<String> get journey =>
      $composableBuilder(column: $table.journey, builder: (column) => column);

  GeneratedColumn<String> get stage => $composableBuilder(column: $table.stage, builder: (column) => column);

  GeneratedColumn<String> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$LearnJourneysTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnJourneysTable,
          JourneyRow,
          $$LearnJourneysTableFilterComposer,
          $$LearnJourneysTableOrderingComposer,
          $$LearnJourneysTableAnnotationComposer,
          $$LearnJourneysTableCreateCompanionBuilder,
          $$LearnJourneysTableUpdateCompanionBuilder,
          (JourneyRow, BaseReferences<_$AppDatabase, $LearnJourneysTable, JourneyRow>),
          JourneyRow,
          PrefetchHooks Function()
        > {
  $$LearnJourneysTableTableManager(_$AppDatabase db, $LearnJourneysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnJourneysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnJourneysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnJourneysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> programId = const Value.absent(),
                Value<String> journey = const Value.absent(),
                Value<String> stage = const Value.absent(),
                Value<String> progress = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnJourneysCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                journey: journey,
                stage: stage,
                progress: progress,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String programId,
                required String journey,
                Value<String> stage = const Value.absent(),
                Value<String> progress = const Value.absent(),
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => LearnJourneysCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                journey: journey,
                stage: stage,
                progress: progress,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnJourneysTable, JourneyRow>(table),
                  BaseReferences<_$AppDatabase, $LearnJourneysTable, JourneyRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnJourneysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnJourneysTable,
      JourneyRow,
      $$LearnJourneysTableFilterComposer,
      $$LearnJourneysTableOrderingComposer,
      $$LearnJourneysTableAnnotationComposer,
      $$LearnJourneysTableCreateCompanionBuilder,
      $$LearnJourneysTableUpdateCompanionBuilder,
      (JourneyRow, BaseReferences<_$AppDatabase, $LearnJourneysTable, JourneyRow>),
      JourneyRow,
      PrefetchHooks Function()
    >;
typedef $$LearnFactSourcesTableCreateCompanionBuilder = LearnFactSourcesCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String programId,
  Value<String> employer,
  required String kind,
  Value<String> url,
  Value<String> title,
  Value<String> sourceDate,
  required String fetchedAt,
  required String body,
  Value<int> rowid,
});
typedef $$LearnFactSourcesTableUpdateCompanionBuilder = LearnFactSourcesCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> programId,
  Value<String> employer,
  Value<String> kind,
  Value<String> url,
  Value<String> title,
  Value<String> sourceDate,
  Value<String> fetchedAt,
  Value<String> body,
  Value<int> rowid,
});

class $$LearnFactSourcesTableFilterComposer extends Composer<_$AppDatabase, $LearnFactSourcesTable> {
  $$LearnFactSourcesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get employer =>
      $composableBuilder(column: $table.employer, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceDate =>
      $composableBuilder(column: $table.sourceDate, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => ColumnFilters(column));
}

class $$LearnFactSourcesTableOrderingComposer extends Composer<_$AppDatabase, $LearnFactSourcesTable> {
  $$LearnFactSourcesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get employer =>
      $composableBuilder(column: $table.employer, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceDate =>
      $composableBuilder(column: $table.sourceDate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => ColumnOrderings(column));
}

class $$LearnFactSourcesTableAnnotationComposer extends Composer<_$AppDatabase, $LearnFactSourcesTable> {
  $$LearnFactSourcesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => column);

  GeneratedColumn<String> get employer =>
      $composableBuilder(column: $table.employer, builder: (column) => column);

  GeneratedColumn<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get url => $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<String> get title => $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get sourceDate =>
      $composableBuilder(column: $table.sourceDate, builder: (column) => column);

  GeneratedColumn<String> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => column);

  GeneratedColumn<String> get body => $composableBuilder(column: $table.body, builder: (column) => column);
}

class $$LearnFactSourcesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnFactSourcesTable,
          FactSource,
          $$LearnFactSourcesTableFilterComposer,
          $$LearnFactSourcesTableOrderingComposer,
          $$LearnFactSourcesTableAnnotationComposer,
          $$LearnFactSourcesTableCreateCompanionBuilder,
          $$LearnFactSourcesTableUpdateCompanionBuilder,
          (FactSource, BaseReferences<_$AppDatabase, $LearnFactSourcesTable, FactSource>),
          FactSource,
          PrefetchHooks Function()
        > {
  $$LearnFactSourcesTableTableManager(_$AppDatabase db, $LearnFactSourcesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnFactSourcesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnFactSourcesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LearnFactSourcesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> programId = const Value.absent(),
                Value<String> employer = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> url = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> sourceDate = const Value.absent(),
                Value<String> fetchedAt = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnFactSourcesCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                employer: employer,
                kind: kind,
                url: url,
                title: title,
                sourceDate: sourceDate,
                fetchedAt: fetchedAt,
                body: body,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String programId,
                Value<String> employer = const Value.absent(),
                required String kind,
                Value<String> url = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> sourceDate = const Value.absent(),
                required String fetchedAt,
                required String body,
                Value<int> rowid = const Value.absent(),
              }) => LearnFactSourcesCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                employer: employer,
                kind: kind,
                url: url,
                title: title,
                sourceDate: sourceDate,
                fetchedAt: fetchedAt,
                body: body,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnFactSourcesTable, FactSource>(table),
                  BaseReferences<_$AppDatabase, $LearnFactSourcesTable, FactSource>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnFactSourcesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnFactSourcesTable,
      FactSource,
      $$LearnFactSourcesTableFilterComposer,
      $$LearnFactSourcesTableOrderingComposer,
      $$LearnFactSourcesTableAnnotationComposer,
      $$LearnFactSourcesTableCreateCompanionBuilder,
      $$LearnFactSourcesTableUpdateCompanionBuilder,
      (FactSource, BaseReferences<_$AppDatabase, $LearnFactSourcesTable, FactSource>),
      FactSource,
      PrefetchHooks Function()
    >;
typedef $$LearnFactsTableCreateCompanionBuilder = LearnFactsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String programId,
  Value<String> employer,
  required String claim,
  Value<String> sourceId,
  Value<String> sourceUrl,
  Value<String> sourceTitle,
  Value<String> sourceDate,
  Value<String> fetchedAt,
  Value<String> quote,
  Value<String> status,
  Value<String> kind,
  Value<String> staleAfter,
  Value<String> origin,
  required String created,
  required String updated,
  Value<int> rowid,
});
typedef $$LearnFactsTableUpdateCompanionBuilder = LearnFactsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> programId,
  Value<String> employer,
  Value<String> claim,
  Value<String> sourceId,
  Value<String> sourceUrl,
  Value<String> sourceTitle,
  Value<String> sourceDate,
  Value<String> fetchedAt,
  Value<String> quote,
  Value<String> status,
  Value<String> kind,
  Value<String> staleAfter,
  Value<String> origin,
  Value<String> created,
  Value<String> updated,
  Value<int> rowid,
});

class $$LearnFactsTableFilterComposer extends Composer<_$AppDatabase, $LearnFactsTable> {
  $$LearnFactsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get employer =>
      $composableBuilder(column: $table.employer, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get claim =>
      $composableBuilder(column: $table.claim, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceUrl =>
      $composableBuilder(column: $table.sourceUrl, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceTitle =>
      $composableBuilder(column: $table.sourceTitle, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceDate =>
      $composableBuilder(column: $table.sourceDate, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get quote =>
      $composableBuilder(column: $table.quote, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get staleAfter =>
      $composableBuilder(column: $table.staleAfter, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get origin =>
      $composableBuilder(column: $table.origin, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$LearnFactsTableOrderingComposer extends Composer<_$AppDatabase, $LearnFactsTable> {
  $$LearnFactsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get employer =>
      $composableBuilder(column: $table.employer, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get claim =>
      $composableBuilder(column: $table.claim, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceUrl =>
      $composableBuilder(column: $table.sourceUrl, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceTitle =>
      $composableBuilder(column: $table.sourceTitle, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceDate =>
      $composableBuilder(column: $table.sourceDate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get quote =>
      $composableBuilder(column: $table.quote, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get staleAfter =>
      $composableBuilder(column: $table.staleAfter, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get origin =>
      $composableBuilder(column: $table.origin, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$LearnFactsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnFactsTable> {
  $$LearnFactsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get programId =>
      $composableBuilder(column: $table.programId, builder: (column) => column);

  GeneratedColumn<String> get employer =>
      $composableBuilder(column: $table.employer, builder: (column) => column);

  GeneratedColumn<String> get claim => $composableBuilder(column: $table.claim, builder: (column) => column);

  GeneratedColumn<String> get sourceId =>
      $composableBuilder(column: $table.sourceId, builder: (column) => column);

  GeneratedColumn<String> get sourceUrl =>
      $composableBuilder(column: $table.sourceUrl, builder: (column) => column);

  GeneratedColumn<String> get sourceTitle =>
      $composableBuilder(column: $table.sourceTitle, builder: (column) => column);

  GeneratedColumn<String> get sourceDate =>
      $composableBuilder(column: $table.sourceDate, builder: (column) => column);

  GeneratedColumn<String> get fetchedAt =>
      $composableBuilder(column: $table.fetchedAt, builder: (column) => column);

  GeneratedColumn<String> get quote => $composableBuilder(column: $table.quote, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get kind => $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get staleAfter =>
      $composableBuilder(column: $table.staleAfter, builder: (column) => column);

  GeneratedColumn<String> get origin =>
      $composableBuilder(column: $table.origin, builder: (column) => column);

  GeneratedColumn<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$LearnFactsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnFactsTable,
          FactCard,
          $$LearnFactsTableFilterComposer,
          $$LearnFactsTableOrderingComposer,
          $$LearnFactsTableAnnotationComposer,
          $$LearnFactsTableCreateCompanionBuilder,
          $$LearnFactsTableUpdateCompanionBuilder,
          (FactCard, BaseReferences<_$AppDatabase, $LearnFactsTable, FactCard>),
          FactCard,
          PrefetchHooks Function()
        > {
  $$LearnFactsTableTableManager(_$AppDatabase db, $LearnFactsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnFactsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnFactsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnFactsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> programId = const Value.absent(),
                Value<String> employer = const Value.absent(),
                Value<String> claim = const Value.absent(),
                Value<String> sourceId = const Value.absent(),
                Value<String> sourceUrl = const Value.absent(),
                Value<String> sourceTitle = const Value.absent(),
                Value<String> sourceDate = const Value.absent(),
                Value<String> fetchedAt = const Value.absent(),
                Value<String> quote = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> staleAfter = const Value.absent(),
                Value<String> origin = const Value.absent(),
                Value<String> created = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnFactsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                employer: employer,
                claim: claim,
                sourceId: sourceId,
                sourceUrl: sourceUrl,
                sourceTitle: sourceTitle,
                sourceDate: sourceDate,
                fetchedAt: fetchedAt,
                quote: quote,
                status: status,
                kind: kind,
                staleAfter: staleAfter,
                origin: origin,
                created: created,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String programId,
                Value<String> employer = const Value.absent(),
                required String claim,
                Value<String> sourceId = const Value.absent(),
                Value<String> sourceUrl = const Value.absent(),
                Value<String> sourceTitle = const Value.absent(),
                Value<String> sourceDate = const Value.absent(),
                Value<String> fetchedAt = const Value.absent(),
                Value<String> quote = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> staleAfter = const Value.absent(),
                Value<String> origin = const Value.absent(),
                required String created,
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => LearnFactsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                programId: programId,
                employer: employer,
                claim: claim,
                sourceId: sourceId,
                sourceUrl: sourceUrl,
                sourceTitle: sourceTitle,
                sourceDate: sourceDate,
                fetchedAt: fetchedAt,
                quote: quote,
                status: status,
                kind: kind,
                staleAfter: staleAfter,
                origin: origin,
                created: created,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnFactsTable, FactCard>(table),
                  BaseReferences<_$AppDatabase, $LearnFactsTable, FactCard>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnFactsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnFactsTable,
      FactCard,
      $$LearnFactsTableFilterComposer,
      $$LearnFactsTableOrderingComposer,
      $$LearnFactsTableAnnotationComposer,
      $$LearnFactsTableCreateCompanionBuilder,
      $$LearnFactsTableUpdateCompanionBuilder,
      (FactCard, BaseReferences<_$AppDatabase, $LearnFactsTable, FactCard>),
      FactCard,
      PrefetchHooks Function()
    >;
typedef $$LearnUnlocksTableCreateCompanionBuilder = LearnUnlocksCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String day,
  Value<int> rowid,
});
typedef $$LearnUnlocksTableUpdateCompanionBuilder = LearnUnlocksCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> day,
  Value<int> rowid,
});

class $$LearnUnlocksTableFilterComposer extends Composer<_$AppDatabase, $LearnUnlocksTable> {
  $$LearnUnlocksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnFilters(column));
}

class $$LearnUnlocksTableOrderingComposer extends Composer<_$AppDatabase, $LearnUnlocksTable> {
  $$LearnUnlocksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnOrderings(column));
}

class $$LearnUnlocksTableAnnotationComposer extends Composer<_$AppDatabase, $LearnUnlocksTable> {
  $$LearnUnlocksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get day => $composableBuilder(column: $table.day, builder: (column) => column);
}

class $$LearnUnlocksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnUnlocksTable,
          Unlock,
          $$LearnUnlocksTableFilterComposer,
          $$LearnUnlocksTableOrderingComposer,
          $$LearnUnlocksTableAnnotationComposer,
          $$LearnUnlocksTableCreateCompanionBuilder,
          $$LearnUnlocksTableUpdateCompanionBuilder,
          (Unlock, BaseReferences<_$AppDatabase, $LearnUnlocksTable, Unlock>),
          Unlock,
          PrefetchHooks Function()
        > {
  $$LearnUnlocksTableTableManager(_$AppDatabase db, $LearnUnlocksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnUnlocksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnUnlocksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnUnlocksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> hlc = const Value.absent(),
            Value<bool> deleted = const Value.absent(),
            Value<String> day = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => LearnUnlocksCompanion(id: id, hlc: hlc, deleted: deleted, day: day, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            Value<String> hlc = const Value.absent(),
            Value<bool> deleted = const Value.absent(),
            required String day,
            Value<int> rowid = const Value.absent(),
          }) => LearnUnlocksCompanion.insert(id: id, hlc: hlc, deleted: deleted, day: day, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnUnlocksTable, Unlock>(table),
                  BaseReferences<_$AppDatabase, $LearnUnlocksTable, Unlock>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnUnlocksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnUnlocksTable,
      Unlock,
      $$LearnUnlocksTableFilterComposer,
      $$LearnUnlocksTableOrderingComposer,
      $$LearnUnlocksTableAnnotationComposer,
      $$LearnUnlocksTableCreateCompanionBuilder,
      $$LearnUnlocksTableUpdateCompanionBuilder,
      (Unlock, BaseReferences<_$AppDatabase, $LearnUnlocksTable, Unlock>),
      Unlock,
      PrefetchHooks Function()
    >;
typedef $$LearnCardsTableCreateCompanionBuilder = LearnCardsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String front,
  required String back,
  Value<String> deck,
  Value<String?> courseId,
  Value<String> image,
  Value<String> audio,
  required String due,
  Value<int> interval,
  Value<double> ease,
  Value<int> reps,
  Value<int> lapses,
  required String created,
  Value<String> ref,
  Value<String> plan,
  Value<String> retired,
  Value<int> rowid,
});
typedef $$LearnCardsTableUpdateCompanionBuilder = LearnCardsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> front,
  Value<String> back,
  Value<String> deck,
  Value<String?> courseId,
  Value<String> image,
  Value<String> audio,
  Value<String> due,
  Value<int> interval,
  Value<double> ease,
  Value<int> reps,
  Value<int> lapses,
  Value<String> created,
  Value<String> ref,
  Value<String> plan,
  Value<String> retired,
  Value<int> rowid,
});

class $$LearnCardsTableFilterComposer extends Composer<_$AppDatabase, $LearnCardsTable> {
  $$LearnCardsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get front =>
      $composableBuilder(column: $table.front, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get back =>
      $composableBuilder(column: $table.back, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get deck =>
      $composableBuilder(column: $table.deck, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get image =>
      $composableBuilder(column: $table.image, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get audio =>
      $composableBuilder(column: $table.audio, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get due =>
      $composableBuilder(column: $table.due, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get interval =>
      $composableBuilder(column: $table.interval, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get ease =>
      $composableBuilder(column: $table.ease, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get reps =>
      $composableBuilder(column: $table.reps, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get lapses =>
      $composableBuilder(column: $table.lapses, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get plan =>
      $composableBuilder(column: $table.plan, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get retired =>
      $composableBuilder(column: $table.retired, builder: (column) => ColumnFilters(column));
}

class $$LearnCardsTableOrderingComposer extends Composer<_$AppDatabase, $LearnCardsTable> {
  $$LearnCardsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get front =>
      $composableBuilder(column: $table.front, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get back =>
      $composableBuilder(column: $table.back, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get deck =>
      $composableBuilder(column: $table.deck, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get image =>
      $composableBuilder(column: $table.image, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get audio =>
      $composableBuilder(column: $table.audio, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get due =>
      $composableBuilder(column: $table.due, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get interval =>
      $composableBuilder(column: $table.interval, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get ease =>
      $composableBuilder(column: $table.ease, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get reps =>
      $composableBuilder(column: $table.reps, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get lapses =>
      $composableBuilder(column: $table.lapses, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get ref =>
      $composableBuilder(column: $table.ref, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get plan =>
      $composableBuilder(column: $table.plan, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get retired =>
      $composableBuilder(column: $table.retired, builder: (column) => ColumnOrderings(column));
}

class $$LearnCardsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnCardsTable> {
  $$LearnCardsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get front => $composableBuilder(column: $table.front, builder: (column) => column);

  GeneratedColumn<String> get back => $composableBuilder(column: $table.back, builder: (column) => column);

  GeneratedColumn<String> get deck => $composableBuilder(column: $table.deck, builder: (column) => column);

  GeneratedColumn<String> get courseId =>
      $composableBuilder(column: $table.courseId, builder: (column) => column);

  GeneratedColumn<String> get image => $composableBuilder(column: $table.image, builder: (column) => column);

  GeneratedColumn<String> get audio => $composableBuilder(column: $table.audio, builder: (column) => column);

  GeneratedColumn<String> get due => $composableBuilder(column: $table.due, builder: (column) => column);

  GeneratedColumn<int> get interval =>
      $composableBuilder(column: $table.interval, builder: (column) => column);

  GeneratedColumn<double> get ease => $composableBuilder(column: $table.ease, builder: (column) => column);

  GeneratedColumn<int> get reps => $composableBuilder(column: $table.reps, builder: (column) => column);

  GeneratedColumn<int> get lapses => $composableBuilder(column: $table.lapses, builder: (column) => column);

  GeneratedColumn<String> get created =>
      $composableBuilder(column: $table.created, builder: (column) => column);

  GeneratedColumn<String> get ref => $composableBuilder(column: $table.ref, builder: (column) => column);

  GeneratedColumn<String> get plan => $composableBuilder(column: $table.plan, builder: (column) => column);

  GeneratedColumn<String> get retired =>
      $composableBuilder(column: $table.retired, builder: (column) => column);
}

class $$LearnCardsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnCardsTable,
          Flashcard,
          $$LearnCardsTableFilterComposer,
          $$LearnCardsTableOrderingComposer,
          $$LearnCardsTableAnnotationComposer,
          $$LearnCardsTableCreateCompanionBuilder,
          $$LearnCardsTableUpdateCompanionBuilder,
          (Flashcard, BaseReferences<_$AppDatabase, $LearnCardsTable, Flashcard>),
          Flashcard,
          PrefetchHooks Function()
        > {
  $$LearnCardsTableTableManager(_$AppDatabase db, $LearnCardsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnCardsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnCardsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnCardsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> front = const Value.absent(),
                Value<String> back = const Value.absent(),
                Value<String> deck = const Value.absent(),
                Value<String?> courseId = const Value.absent(),
                Value<String> image = const Value.absent(),
                Value<String> audio = const Value.absent(),
                Value<String> due = const Value.absent(),
                Value<int> interval = const Value.absent(),
                Value<double> ease = const Value.absent(),
                Value<int> reps = const Value.absent(),
                Value<int> lapses = const Value.absent(),
                Value<String> created = const Value.absent(),
                Value<String> ref = const Value.absent(),
                Value<String> plan = const Value.absent(),
                Value<String> retired = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnCardsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                front: front,
                back: back,
                deck: deck,
                courseId: courseId,
                image: image,
                audio: audio,
                due: due,
                interval: interval,
                ease: ease,
                reps: reps,
                lapses: lapses,
                created: created,
                ref: ref,
                plan: plan,
                retired: retired,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String front,
                required String back,
                Value<String> deck = const Value.absent(),
                Value<String?> courseId = const Value.absent(),
                Value<String> image = const Value.absent(),
                Value<String> audio = const Value.absent(),
                required String due,
                Value<int> interval = const Value.absent(),
                Value<double> ease = const Value.absent(),
                Value<int> reps = const Value.absent(),
                Value<int> lapses = const Value.absent(),
                required String created,
                Value<String> ref = const Value.absent(),
                Value<String> plan = const Value.absent(),
                Value<String> retired = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnCardsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                front: front,
                back: back,
                deck: deck,
                courseId: courseId,
                image: image,
                audio: audio,
                due: due,
                interval: interval,
                ease: ease,
                reps: reps,
                lapses: lapses,
                created: created,
                ref: ref,
                plan: plan,
                retired: retired,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnCardsTable, Flashcard>(table),
                  BaseReferences<_$AppDatabase, $LearnCardsTable, Flashcard>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnCardsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnCardsTable,
      Flashcard,
      $$LearnCardsTableFilterComposer,
      $$LearnCardsTableOrderingComposer,
      $$LearnCardsTableAnnotationComposer,
      $$LearnCardsTableCreateCompanionBuilder,
      $$LearnCardsTableUpdateCompanionBuilder,
      (Flashcard, BaseReferences<_$AppDatabase, $LearnCardsTable, Flashcard>),
      Flashcard,
      PrefetchHooks Function()
    >;
typedef $$LearnReviewsTableCreateCompanionBuilder = LearnReviewsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String cardId,
  required String day,
  required int grade,
  Value<int> rowid,
});
typedef $$LearnReviewsTableUpdateCompanionBuilder = LearnReviewsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> cardId,
  Value<String> day,
  Value<int> grade,
  Value<int> rowid,
});

class $$LearnReviewsTableFilterComposer extends Composer<_$AppDatabase, $LearnReviewsTable> {
  $$LearnReviewsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cardId =>
      $composableBuilder(column: $table.cardId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get grade =>
      $composableBuilder(column: $table.grade, builder: (column) => ColumnFilters(column));
}

class $$LearnReviewsTableOrderingComposer extends Composer<_$AppDatabase, $LearnReviewsTable> {
  $$LearnReviewsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cardId =>
      $composableBuilder(column: $table.cardId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get day =>
      $composableBuilder(column: $table.day, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get grade =>
      $composableBuilder(column: $table.grade, builder: (column) => ColumnOrderings(column));
}

class $$LearnReviewsTableAnnotationComposer extends Composer<_$AppDatabase, $LearnReviewsTable> {
  $$LearnReviewsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get cardId =>
      $composableBuilder(column: $table.cardId, builder: (column) => column);

  GeneratedColumn<String> get day => $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<int> get grade => $composableBuilder(column: $table.grade, builder: (column) => column);
}

class $$LearnReviewsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearnReviewsTable,
          CardReview,
          $$LearnReviewsTableFilterComposer,
          $$LearnReviewsTableOrderingComposer,
          $$LearnReviewsTableAnnotationComposer,
          $$LearnReviewsTableCreateCompanionBuilder,
          $$LearnReviewsTableUpdateCompanionBuilder,
          (CardReview, BaseReferences<_$AppDatabase, $LearnReviewsTable, CardReview>),
          CardReview,
          PrefetchHooks Function()
        > {
  $$LearnReviewsTableTableManager(_$AppDatabase db, $LearnReviewsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LearnReviewsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LearnReviewsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LearnReviewsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> cardId = const Value.absent(),
                Value<String> day = const Value.absent(),
                Value<int> grade = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearnReviewsCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                cardId: cardId,
                day: day,
                grade: grade,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String cardId,
                required String day,
                required int grade,
                Value<int> rowid = const Value.absent(),
              }) => LearnReviewsCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                cardId: cardId,
                day: day,
                grade: grade,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LearnReviewsTable, CardReview>(table),
                  BaseReferences<_$AppDatabase, $LearnReviewsTable, CardReview>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LearnReviewsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearnReviewsTable,
      CardReview,
      $$LearnReviewsTableFilterComposer,
      $$LearnReviewsTableOrderingComposer,
      $$LearnReviewsTableAnnotationComposer,
      $$LearnReviewsTableCreateCompanionBuilder,
      $$LearnReviewsTableUpdateCompanionBuilder,
      (CardReview, BaseReferences<_$AppDatabase, $LearnReviewsTable, CardReview>),
      CardReview,
      PrefetchHooks Function()
    >;
typedef $$BridgeStudyPlansTableCreateCompanionBuilder = BridgeStudyPlansCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String source,
  required String plan,
  required String updated,
  Value<int> rowid,
});
typedef $$BridgeStudyPlansTableUpdateCompanionBuilder = BridgeStudyPlansCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> source,
  Value<String> plan,
  Value<String> updated,
  Value<int> rowid,
});

class $$BridgeStudyPlansTableFilterComposer extends Composer<_$AppDatabase, $BridgeStudyPlansTable> {
  $$BridgeStudyPlansTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get plan =>
      $composableBuilder(column: $table.plan, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$BridgeStudyPlansTableOrderingComposer extends Composer<_$AppDatabase, $BridgeStudyPlansTable> {
  $$BridgeStudyPlansTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get plan =>
      $composableBuilder(column: $table.plan, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$BridgeStudyPlansTableAnnotationComposer extends Composer<_$AppDatabase, $BridgeStudyPlansTable> {
  $$BridgeStudyPlansTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get plan => $composableBuilder(column: $table.plan, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$BridgeStudyPlansTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BridgeStudyPlansTable,
          StudyPlan,
          $$BridgeStudyPlansTableFilterComposer,
          $$BridgeStudyPlansTableOrderingComposer,
          $$BridgeStudyPlansTableAnnotationComposer,
          $$BridgeStudyPlansTableCreateCompanionBuilder,
          $$BridgeStudyPlansTableUpdateCompanionBuilder,
          (StudyPlan, BaseReferences<_$AppDatabase, $BridgeStudyPlansTable, StudyPlan>),
          StudyPlan,
          PrefetchHooks Function()
        > {
  $$BridgeStudyPlansTableTableManager(_$AppDatabase db, $BridgeStudyPlansTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$BridgeStudyPlansTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$BridgeStudyPlansTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BridgeStudyPlansTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> plan = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BridgeStudyPlansCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                source: source,
                plan: plan,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String source,
                required String plan,
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => BridgeStudyPlansCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                source: source,
                plan: plan,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BridgeStudyPlansTable, StudyPlan>(table),
                  BaseReferences<_$AppDatabase, $BridgeStudyPlansTable, StudyPlan>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BridgeStudyPlansTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BridgeStudyPlansTable,
      StudyPlan,
      $$BridgeStudyPlansTableFilterComposer,
      $$BridgeStudyPlansTableOrderingComposer,
      $$BridgeStudyPlansTableAnnotationComposer,
      $$BridgeStudyPlansTableCreateCompanionBuilder,
      $$BridgeStudyPlansTableUpdateCompanionBuilder,
      (StudyPlan, BaseReferences<_$AppDatabase, $BridgeStudyPlansTable, StudyPlan>),
      StudyPlan,
      PrefetchHooks Function()
    >;
typedef $$BridgeStudyProgressTableCreateCompanionBuilder = BridgeStudyProgressCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> planUpdated,
  Value<String> progress,
  required String updated,
  Value<int> rowid,
});
typedef $$BridgeStudyProgressTableUpdateCompanionBuilder = BridgeStudyProgressCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> planUpdated,
  Value<String> progress,
  Value<String> updated,
  Value<int> rowid,
});

class $$BridgeStudyProgressTableFilterComposer extends Composer<_$AppDatabase, $BridgeStudyProgressTable> {
  $$BridgeStudyProgressTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get planUpdated =>
      $composableBuilder(column: $table.planUpdated, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$BridgeStudyProgressTableOrderingComposer extends Composer<_$AppDatabase, $BridgeStudyProgressTable> {
  $$BridgeStudyProgressTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get planUpdated =>
      $composableBuilder(column: $table.planUpdated, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$BridgeStudyProgressTableAnnotationComposer
    extends Composer<_$AppDatabase, $BridgeStudyProgressTable> {
  $$BridgeStudyProgressTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get planUpdated =>
      $composableBuilder(column: $table.planUpdated, builder: (column) => column);

  GeneratedColumn<String> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$BridgeStudyProgressTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BridgeStudyProgressTable,
          StudyProgressRow,
          $$BridgeStudyProgressTableFilterComposer,
          $$BridgeStudyProgressTableOrderingComposer,
          $$BridgeStudyProgressTableAnnotationComposer,
          $$BridgeStudyProgressTableCreateCompanionBuilder,
          $$BridgeStudyProgressTableUpdateCompanionBuilder,
          (StudyProgressRow, BaseReferences<_$AppDatabase, $BridgeStudyProgressTable, StudyProgressRow>),
          StudyProgressRow,
          PrefetchHooks Function()
        > {
  $$BridgeStudyProgressTableTableManager(_$AppDatabase db, $BridgeStudyProgressTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$BridgeStudyProgressTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$BridgeStudyProgressTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BridgeStudyProgressTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> planUpdated = const Value.absent(),
                Value<String> progress = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BridgeStudyProgressCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                planUpdated: planUpdated,
                progress: progress,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> planUpdated = const Value.absent(),
                Value<String> progress = const Value.absent(),
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => BridgeStudyProgressCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                planUpdated: planUpdated,
                progress: progress,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BridgeStudyProgressTable, StudyProgressRow>(table),
                  BaseReferences<_$AppDatabase, $BridgeStudyProgressTable, StudyProgressRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BridgeStudyProgressTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BridgeStudyProgressTable,
      StudyProgressRow,
      $$BridgeStudyProgressTableFilterComposer,
      $$BridgeStudyProgressTableOrderingComposer,
      $$BridgeStudyProgressTableAnnotationComposer,
      $$BridgeStudyProgressTableCreateCompanionBuilder,
      $$BridgeStudyProgressTableUpdateCompanionBuilder,
      (StudyProgressRow, BaseReferences<_$AppDatabase, $BridgeStudyProgressTable, StudyProgressRow>),
      StudyProgressRow,
      PrefetchHooks Function()
    >;
typedef $$BridgeWorkLogTableCreateCompanionBuilder = BridgeWorkLogCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String source,
  required String log,
  required String updated,
  Value<int> rowid,
});
typedef $$BridgeWorkLogTableUpdateCompanionBuilder = BridgeWorkLogCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> source,
  Value<String> log,
  Value<String> updated,
  Value<int> rowid,
});

class $$BridgeWorkLogTableFilterComposer extends Composer<_$AppDatabase, $BridgeWorkLogTable> {
  $$BridgeWorkLogTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get log =>
      $composableBuilder(column: $table.log, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnFilters(column));
}

class $$BridgeWorkLogTableOrderingComposer extends Composer<_$AppDatabase, $BridgeWorkLogTable> {
  $$BridgeWorkLogTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get log =>
      $composableBuilder(column: $table.log, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => ColumnOrderings(column));
}

class $$BridgeWorkLogTableAnnotationComposer extends Composer<_$AppDatabase, $BridgeWorkLogTable> {
  $$BridgeWorkLogTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get log => $composableBuilder(column: $table.log, builder: (column) => column);

  GeneratedColumn<String> get updated =>
      $composableBuilder(column: $table.updated, builder: (column) => column);
}

class $$BridgeWorkLogTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BridgeWorkLogTable,
          WorkLogRow,
          $$BridgeWorkLogTableFilterComposer,
          $$BridgeWorkLogTableOrderingComposer,
          $$BridgeWorkLogTableAnnotationComposer,
          $$BridgeWorkLogTableCreateCompanionBuilder,
          $$BridgeWorkLogTableUpdateCompanionBuilder,
          (WorkLogRow, BaseReferences<_$AppDatabase, $BridgeWorkLogTable, WorkLogRow>),
          WorkLogRow,
          PrefetchHooks Function()
        > {
  $$BridgeWorkLogTableTableManager(_$AppDatabase db, $BridgeWorkLogTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$BridgeWorkLogTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$BridgeWorkLogTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$BridgeWorkLogTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> log = const Value.absent(),
                Value<String> updated = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BridgeWorkLogCompanion(
                id: id,
                hlc: hlc,
                deleted: deleted,
                source: source,
                log: log,
                updated: updated,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> hlc = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                required String source,
                required String log,
                required String updated,
                Value<int> rowid = const Value.absent(),
              }) => BridgeWorkLogCompanion.insert(
                id: id,
                hlc: hlc,
                deleted: deleted,
                source: source,
                log: log,
                updated: updated,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BridgeWorkLogTable, WorkLogRow>(table),
                  BaseReferences<_$AppDatabase, $BridgeWorkLogTable, WorkLogRow>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BridgeWorkLogTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BridgeWorkLogTable,
      WorkLogRow,
      $$BridgeWorkLogTableFilterComposer,
      $$BridgeWorkLogTableOrderingComposer,
      $$BridgeWorkLogTableAnnotationComposer,
      $$BridgeWorkLogTableCreateCompanionBuilder,
      $$BridgeWorkLogTableUpdateCompanionBuilder,
      (WorkLogRow, BaseReferences<_$AppDatabase, $BridgeWorkLogTable, WorkLogRow>),
      WorkLogRow,
      PrefetchHooks Function()
    >;
typedef $$PrefsTableCreateCompanionBuilder = PrefsCompanion Function({
  required String id,
  Value<String> hlc,
  Value<bool> deleted,
  required String value,
  Value<int> rowid,
});
typedef $$PrefsTableUpdateCompanionBuilder = PrefsCompanion Function({
  Value<String> id,
  Value<String> hlc,
  Value<bool> deleted,
  Value<String> value,
  Value<int> rowid,
});

class $$PrefsTableFilterComposer extends Composer<_$AppDatabase, $PrefsTable> {
  $$PrefsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnFilters(column));
}

class $$PrefsTableOrderingComposer extends Composer<_$AppDatabase, $PrefsTable> {
  $$PrefsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get hlc =>
      $composableBuilder(column: $table.hlc, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $$PrefsTableAnnotationComposer extends Composer<_$AppDatabase, $PrefsTable> {
  $$PrefsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get hlc => $composableBuilder(column: $table.hlc, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get value => $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$PrefsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PrefsTable,
          Pref,
          $$PrefsTableFilterComposer,
          $$PrefsTableOrderingComposer,
          $$PrefsTableAnnotationComposer,
          $$PrefsTableCreateCompanionBuilder,
          $$PrefsTableUpdateCompanionBuilder,
          (Pref, BaseReferences<_$AppDatabase, $PrefsTable, Pref>),
          Pref,
          PrefetchHooks Function()
        > {
  $$PrefsTableTableManager(_$AppDatabase db, $PrefsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$PrefsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$PrefsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$PrefsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> hlc = const Value.absent(),
            Value<bool> deleted = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => PrefsCompanion(id: id, hlc: hlc, deleted: deleted, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            Value<String> hlc = const Value.absent(),
            Value<bool> deleted = const Value.absent(),
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => PrefsCompanion.insert(id: id, hlc: hlc, deleted: deleted, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PrefsTable, Pref>(table),
                  BaseReferences<_$AppDatabase, $PrefsTable, Pref>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PrefsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PrefsTable,
      Pref,
      $$PrefsTableFilterComposer,
      $$PrefsTableOrderingComposer,
      $$PrefsTableAnnotationComposer,
      $$PrefsTableCreateCompanionBuilder,
      $$PrefsTableUpdateCompanionBuilder,
      (Pref, BaseReferences<_$AppDatabase, $PrefsTable, Pref>),
      Pref,
      PrefetchHooks Function()
    >;
typedef $$OutboxTableCreateCompanionBuilder = OutboxCompanion Function({
  required String entity,
  required String rowId,
  Value<int?> seq,
  Value<int> rowid,
});
typedef $$OutboxTableUpdateCompanionBuilder = OutboxCompanion Function({
  Value<String> entity,
  Value<String> rowId,
  Value<int?> seq,
  Value<int> rowid,
});

class $$OutboxTableFilterComposer extends Composer<_$AppDatabase, $OutboxTable> {
  $$OutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get entity =>
      $composableBuilder(column: $table.entity, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get rowId =>
      $composableBuilder(column: $table.rowId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => ColumnFilters(column));
}

class $$OutboxTableOrderingComposer extends Composer<_$AppDatabase, $OutboxTable> {
  $$OutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get entity =>
      $composableBuilder(column: $table.entity, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get rowId =>
      $composableBuilder(column: $table.rowId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => ColumnOrderings(column));
}

class $$OutboxTableAnnotationComposer extends Composer<_$AppDatabase, $OutboxTable> {
  $$OutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get entity =>
      $composableBuilder(column: $table.entity, builder: (column) => column);

  GeneratedColumn<String> get rowId => $composableBuilder(column: $table.rowId, builder: (column) => column);

  GeneratedColumn<int> get seq => $composableBuilder(column: $table.seq, builder: (column) => column);
}

class $$OutboxTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OutboxTable,
          OutboxItem,
          $$OutboxTableFilterComposer,
          $$OutboxTableOrderingComposer,
          $$OutboxTableAnnotationComposer,
          $$OutboxTableCreateCompanionBuilder,
          $$OutboxTableUpdateCompanionBuilder,
          (OutboxItem, BaseReferences<_$AppDatabase, $OutboxTable, OutboxItem>),
          OutboxItem,
          PrefetchHooks Function()
        > {
  $$OutboxTableTableManager(_$AppDatabase db, $OutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$OutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$OutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$OutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> entity = const Value.absent(),
            Value<String> rowId = const Value.absent(),
            Value<int?> seq = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => OutboxCompanion(entity: entity, rowId: rowId, seq: seq, rowid: rowid),
          createCompanionCallback: ({
            required String entity,
            required String rowId,
            Value<int?> seq = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => OutboxCompanion.insert(entity: entity, rowId: rowId, seq: seq, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OutboxTable, OutboxItem>(table),
                  BaseReferences<_$AppDatabase, $OutboxTable, OutboxItem>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OutboxTable,
      OutboxItem,
      $$OutboxTableFilterComposer,
      $$OutboxTableOrderingComposer,
      $$OutboxTableAnnotationComposer,
      $$OutboxTableCreateCompanionBuilder,
      $$OutboxTableUpdateCompanionBuilder,
      (OutboxItem, BaseReferences<_$AppDatabase, $OutboxTable, OutboxItem>),
      OutboxItem,
      PrefetchHooks Function()
    >;
typedef $$SyncCursorsTableCreateCompanionBuilder = SyncCursorsCompanion Function({
  required String deviceId,
  required int seq,
  Value<int> rowid,
});
typedef $$SyncCursorsTableUpdateCompanionBuilder = SyncCursorsCompanion Function({
  Value<String> deviceId,
  Value<int> seq,
  Value<int> rowid,
});

class $$SyncCursorsTableFilterComposer extends Composer<_$AppDatabase, $SyncCursorsTable> {
  $$SyncCursorsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => ColumnFilters(column));
}

class $$SyncCursorsTableOrderingComposer extends Composer<_$AppDatabase, $SyncCursorsTable> {
  $$SyncCursorsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get seq =>
      $composableBuilder(column: $table.seq, builder: (column) => ColumnOrderings(column));
}

class $$SyncCursorsTableAnnotationComposer extends Composer<_$AppDatabase, $SyncCursorsTable> {
  $$SyncCursorsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<int> get seq => $composableBuilder(column: $table.seq, builder: (column) => column);
}

class $$SyncCursorsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncCursorsTable,
          SyncCursor,
          $$SyncCursorsTableFilterComposer,
          $$SyncCursorsTableOrderingComposer,
          $$SyncCursorsTableAnnotationComposer,
          $$SyncCursorsTableCreateCompanionBuilder,
          $$SyncCursorsTableUpdateCompanionBuilder,
          (SyncCursor, BaseReferences<_$AppDatabase, $SyncCursorsTable, SyncCursor>),
          SyncCursor,
          PrefetchHooks Function()
        > {
  $$SyncCursorsTableTableManager(_$AppDatabase db, $SyncCursorsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$SyncCursorsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$SyncCursorsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$SyncCursorsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> deviceId = const Value.absent(),
            Value<int> seq = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SyncCursorsCompanion(deviceId: deviceId, seq: seq, rowid: rowid),
          createCompanionCallback: ({
            required String deviceId,
            required int seq,
            Value<int> rowid = const Value.absent(),
          }) => SyncCursorsCompanion.insert(deviceId: deviceId, seq: seq, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncCursorsTable, SyncCursor>(table),
                  BaseReferences<_$AppDatabase, $SyncCursorsTable, SyncCursor>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncCursorsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncCursorsTable,
      SyncCursor,
      $$SyncCursorsTableFilterComposer,
      $$SyncCursorsTableOrderingComposer,
      $$SyncCursorsTableAnnotationComposer,
      $$SyncCursorsTableCreateCompanionBuilder,
      $$SyncCursorsTableUpdateCompanionBuilder,
      (SyncCursor, BaseReferences<_$AppDatabase, $SyncCursorsTable, SyncCursor>),
      SyncCursor,
      PrefetchHooks Function()
    >;
typedef $$LocalSettingsTableCreateCompanionBuilder = LocalSettingsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$LocalSettingsTableUpdateCompanionBuilder = LocalSettingsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$LocalSettingsTableFilterComposer extends Composer<_$AppDatabase, $LocalSettingsTable> {
  $$LocalSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnFilters(column));
}

class $$LocalSettingsTableOrderingComposer extends Composer<_$AppDatabase, $LocalSettingsTable> {
  $$LocalSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $$LocalSettingsTableAnnotationComposer extends Composer<_$AppDatabase, $LocalSettingsTable> {
  $$LocalSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key => $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value => $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$LocalSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LocalSettingsTable,
          LocalSetting,
          $$LocalSettingsTableFilterComposer,
          $$LocalSettingsTableOrderingComposer,
          $$LocalSettingsTableAnnotationComposer,
          $$LocalSettingsTableCreateCompanionBuilder,
          $$LocalSettingsTableUpdateCompanionBuilder,
          (LocalSetting, BaseReferences<_$AppDatabase, $LocalSettingsTable, LocalSetting>),
          LocalSetting,
          PrefetchHooks Function()
        > {
  $$LocalSettingsTableTableManager(_$AppDatabase db, $LocalSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$LocalSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$LocalSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$LocalSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => LocalSettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => LocalSettingsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSettingsTable, LocalSetting>(table),
                  BaseReferences<_$AppDatabase, $LocalSettingsTable, LocalSetting>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LocalSettingsTable,
      LocalSetting,
      $$LocalSettingsTableFilterComposer,
      $$LocalSettingsTableOrderingComposer,
      $$LocalSettingsTableAnnotationComposer,
      $$LocalSettingsTableCreateCompanionBuilder,
      $$LocalSettingsTableUpdateCompanionBuilder,
      (LocalSetting, BaseReferences<_$AppDatabase, $LocalSettingsTable, LocalSetting>),
      LocalSetting,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$LearnProgramsTableTableManager get learnPrograms =>
      $$LearnProgramsTableTableManager(_db, _db.learnPrograms);
  $$LearnCoursesTableTableManager get learnCourses => $$LearnCoursesTableTableManager(_db, _db.learnCourses);
  $$LearnTopicsTableTableManager get learnTopics => $$LearnTopicsTableTableManager(_db, _db.learnTopics);
  $$LearnItemsTableTableManager get learnItems => $$LearnItemsTableTableManager(_db, _db.learnItems);
  $$LearnCriteriaTableTableManager get learnCriteria =>
      $$LearnCriteriaTableTableManager(_db, _db.learnCriteria);
  $$LearnSessionsTableTableManager get learnSessions =>
      $$LearnSessionsTableTableManager(_db, _db.learnSessions);
  $$LearnAssessmentsTableTableManager get learnAssessments =>
      $$LearnAssessmentsTableTableManager(_db, _db.learnAssessments);
  $$LearnSkillsTableTableManager get learnSkills => $$LearnSkillsTableTableManager(_db, _db.learnSkills);
  $$LearnPortfolioTableTableManager get learnPortfolio =>
      $$LearnPortfolioTableTableManager(_db, _db.learnPortfolio);
  $$LearnNotesTableTableManager get learnNotes => $$LearnNotesTableTableManager(_db, _db.learnNotes);
  $$LearnStoriesTableTableManager get learnStories => $$LearnStoriesTableTableManager(_db, _db.learnStories);
  $$LearnRoundsTableTableManager get learnRounds => $$LearnRoundsTableTableManager(_db, _db.learnRounds);
  $$LearnJourneysTableTableManager get learnJourneys =>
      $$LearnJourneysTableTableManager(_db, _db.learnJourneys);
  $$LearnFactSourcesTableTableManager get learnFactSources =>
      $$LearnFactSourcesTableTableManager(_db, _db.learnFactSources);
  $$LearnFactsTableTableManager get learnFacts => $$LearnFactsTableTableManager(_db, _db.learnFacts);
  $$LearnUnlocksTableTableManager get learnUnlocks => $$LearnUnlocksTableTableManager(_db, _db.learnUnlocks);
  $$LearnCardsTableTableManager get learnCards => $$LearnCardsTableTableManager(_db, _db.learnCards);
  $$LearnReviewsTableTableManager get learnReviews => $$LearnReviewsTableTableManager(_db, _db.learnReviews);
  $$BridgeStudyPlansTableTableManager get bridgeStudyPlans =>
      $$BridgeStudyPlansTableTableManager(_db, _db.bridgeStudyPlans);
  $$BridgeStudyProgressTableTableManager get bridgeStudyProgress =>
      $$BridgeStudyProgressTableTableManager(_db, _db.bridgeStudyProgress);
  $$BridgeWorkLogTableTableManager get bridgeWorkLog =>
      $$BridgeWorkLogTableTableManager(_db, _db.bridgeWorkLog);
  $$PrefsTableTableManager get prefs => $$PrefsTableTableManager(_db, _db.prefs);
  $$OutboxTableTableManager get outbox => $$OutboxTableTableManager(_db, _db.outbox);
  $$SyncCursorsTableTableManager get syncCursors => $$SyncCursorsTableTableManager(_db, _db.syncCursors);
  $$LocalSettingsTableTableManager get localSettings =>
      $$LocalSettingsTableTableManager(_db, _db.localSettings);
}
