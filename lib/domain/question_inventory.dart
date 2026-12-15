/// The question inventory (plan A3): every question an application form
/// asked, with where it was seen and its limit; approved answers in short,
/// medium and full wordings; which application used which wording and how
/// it went (shortlisted or not, from the application's stage); and similar
/// questions grouped under one master answer. Grouping needs no AI: the
/// questions' words are compared after filler words are taken out.
library;

import 'package:brahma_core/brahma_core.dart' show newId;
import 'package:drift/drift.dart';

import '../db/database.dart';
import 'activity.dart' show activityTime;
import 'book.dart';
import 'pipeline.dart';

/// Short, medium and full: the lengths an answer is kept in.
const answerLengths = ['short', 'medium', 'full'];

/// Words that do not tell one question from another.
const _filler = {
  'a',
  'an',
  'the',
  'please',
  'your',
  'you',
  'yours',
  'yourself',
  'of',
  'to',
  'in',
  'on',
  'for',
  'and',
  'or',
  'with',
  'this',
  'that',
  'these',
  'those',
  'how',
  'what',
  'why',
  'when',
  'where',
  'which',
  'who',
  'do',
  'does',
  'did',
  'is',
  'are',
  'was',
  'were',
  'be',
  'been',
  'we',
  'us',
  'our',
  'give',
  'provide',
  'describe',
  'tell',
  'about',
  'explain',
  'outline',
  'detail',
  'details',
  'any',
  'have',
  'has',
  'had',
  'can',
  'could',
  'would',
  'will',
  'should',
  'i',
  'me',
  'my',
  'it',
  'its',
  'as',
  'at',
  'by',
  'from',
  'if',
  'so',
  'than',
  'then',
  'there',
  'max',
  'maximum',
  'words',
  'word',
  'characters',
  'character',
  'chars',
  'up',
  'limit',
  'no',
  'more',
  'not',
  'exceed',
  'state',
  'list',
  'briefly',
  'include',
  'including',
  'answer',
  'question',
  'below',
  'box',
  'here',
};

/// [question] for comparing: lower case, no punctuation, no limits, no
/// filler words, each word once, in order, with plurals and -ing/-ed cut
/// and common synonyms made one word.
String normaliseQuestion(String question) {
  final t = question
      .toLowerCase()
      .replaceAll(RegExp(r'\(?\b\d[\d,]*\s*(words?|characters?|chars?)\b\)?'), ' ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
  final seen = <String>{};
  final out = <String>[];
  for (final w in t.split(' ')) {
    if (w.isEmpty || _filler.contains(w)) continue;
    final s = _stem(w);
    final word = _same[s] ?? s;
    if (seen.add(word)) out.add(word);
  }
  return out.join(' ');
}

/// Words forms use for the same thing, after [_stem], as one word: "why
/// do you want to work for us" and "why are you applying to our
/// organisation" ask the same.
const _same = {
  'wish': 'want',
  'apply': 'want',
  'interest': 'want',
  'motivat': 'want',
  'motivation': 'want',
  'organisation': 'employer',
  'organization': 'employer',
  'company': 'employer',
  'trust': 'employer',
  'role': 'job',
  'post': 'job',
  'position': 'job',
  'vacancy': 'job',
  'join': 'work',
  'employment': 'work',
  'skill': 'experience',
  'example': 'time',
  'occasion': 'time',
  'situation': 'time',
};

String _stem(String w) {
  if (w.length > 5 && w.endsWith('ing')) return w.substring(0, w.length - 3);
  if (w.length > 4 && w.endsWith('ied')) return '${w.substring(0, w.length - 3)}y';
  if (w.length > 4 && w.endsWith('ies')) return '${w.substring(0, w.length - 3)}y';
  if (w.length > 4 && w.endsWith('ed')) return w.substring(0, w.length - 2);
  if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) return w.substring(0, w.length - 1);
  return w;
}

/// How alike two normalised questions are, 0 to 1: the share of words they
/// have in common (Jaccard).
double questionSimilarity(String a, String b) {
  final x = a.split(' ').where((w) => w.isNotEmpty).toSet();
  final y = b.split(' ').where((w) => w.isNotEmpty).toSet();
  if (x.isEmpty || y.isEmpty) return 0;
  return x.intersection(y).length / x.union(y).length;
}

/// Two questions this alike or more are put in one group.
const sameQuestionAt = 0.5;

/// How an application that used a wording went.
enum UseOutcome {
  shortlisted('Shortlisted'),
  notShortlisted('Not shortlisted'),
  waiting('No answer yet');

  const UseOutcome(this.label);
  final String label;
}

/// The outcome an application's [stage] shows: past the application stage
/// is shortlisted; turned down or no reply is not, unless it got to an
/// interview ([interviewed]) first.
UseOutcome outcomeOf(Stage stage, {bool interviewed = false}) => switch (stage) {
  Stage.screening ||
  Stage.interview ||
  Stage.waitingList ||
  Stage.offer ||
  Stage.checks ||
  Stage.accepted => UseOutcome.shortlisted,
  Stage.rejected || Stage.noReply => interviewed ? UseOutcome.shortlisted : UseOutcome.notShortlisted,
  Stage.preparing || Stage.applied || Stage.withdrawn => UseOutcome.waiting,
};

/// How a wording has done: times used, and the outcomes so far.
class WordingRecord {
  const WordingRecord({this.used = 0, this.shortlisted = 0, this.notShortlisted = 0});
  final int used, shortlisted, notShortlisted;

  /// Shortlisted out of the uses with an outcome; null before any.
  double? get rate {
    final n = shortlisted + notShortlisted;
    return n == 0 ? null : shortlisted / n;
  }

  String get summary {
    if (used == 0) return 'Not used yet';
    final told = shortlisted + notShortlisted;
    return 'Used $used ${used == 1 ? 'time' : 'times'}'
        '${told == 0 ? '' : ', shortlisted $shortlisted of $told'}';
  }
}

/// A group of similar questions with its answers.
class QuestionGroup {
  const QuestionGroup({required this.id, required this.questions, required this.answers});
  final String id;

  /// Oldest first; the first is the one that started the group.
  final List<FormQuestion> questions;
  final List<FormAnswer> answers;

  FormQuestion get first => questions.first;

  /// The approved master wording of [length], or null.
  FormAnswer? master(String length) =>
      answers.where((a) => a.length == length && a.master && a.status == 'approved').firstOrNull;

  bool get answered => answers.any((a) => a.status == 'approved');

  /// The tightest limit any of its questions set.
  ({int? words, int? chars}) get tightest {
    int? w, c;
    for (final q in questions) {
      if (q.wordLimit != null && (w == null || q.wordLimit! < w)) w = q.wordLimit;
      if (q.charLimit != null && (c == null || q.charLimit! < c)) c = q.charLimit;
    }
    return (words: w, chars: c);
  }
}

/// [questions] and [answers] as groups, the newest question's group first.
List<QuestionGroup> groupQuestions(List<FormQuestion> questions, List<FormAnswer> answers) {
  final byGroup = <String, List<FormQuestion>>{};
  for (final q in [...questions]..sort((a, b) => a.firstSeen.compareTo(b.firstSeen))) {
    byGroup.putIfAbsent(q.groupId, () => []).add(q);
  }
  final groups = [
    for (final e in byGroup.entries)
      QuestionGroup(
        id: e.key,
        questions: e.value,
        answers: answers.where((a) => a.groupId == e.key).toList(),
      ),
  ];
  groups.sort((a, b) => b.questions.last.firstSeen.compareTo(a.questions.last.firstSeen));
  return groups;
}

/// Whether [answer] fits a limit of [words] and [chars].
bool fitsLimit(String answer, {int? words, int? chars}) =>
    (words == null || RegExp(r'\S+').allMatches(answer).length <= words) &&
    (chars == null || answer.length <= chars);

/// The best approved wording in [group] for a limit: masters before
/// others, then the one shortlisted most often, then the longest that fits.
FormAnswer? pickWording(
  QuestionGroup group, {
  int? words,
  int? chars,
  Map<String, WordingRecord> records = const {},
}) {
  final approved = group.answers.where((a) => a.status == 'approved').toList();
  int order(String length) => answerLengths.indexOf(length);
  approved.sort((a, b) {
    if (a.master != b.master) return a.master ? -1 : 1;
    final ra = records[a.id]?.rate ?? -1, rb = records[b.id]?.rate ?? -1;
    if (ra != rb) return rb.compareTo(ra);
    return order(b.length).compareTo(order(a.length));
  });
  return approved.where((a) => fitsLimit(a.body, words: words, chars: chars)).firstOrNull;
}

/// The group in [groups] most like [question], at [sameQuestionAt] or
/// more, or null.
QuestionGroup? closestGroup(List<QuestionGroup> groups, String question) {
  final n = normaliseQuestion(question);
  QuestionGroup? best;
  var score = 0.0;
  for (final g in groups) {
    for (final q in g.questions) {
      final s = questionSimilarity(n, q.normalised);
      if (s > score) {
        score = s;
        best = g;
      }
    }
  }
  return score >= sameQuestionAt ? best : null;
}

/// What a question asks, why it matters and where to find the answer, with
/// a first draft to change. Said for each new question (help philosophy).
class QuestionGuide {
  const QuestionGuide({required this.asks, required this.why, required this.where, this.draft = ''});
  final String asks, why, where;

  /// A start to edit; it stays Suggested until the person approves it.
  final String draft;
}

/// A guide for [question] from its words; no AI needed.
QuestionGuide guideFor(String question, {String role = '', String employer = ''}) {
  final q = question.toLowerCase();
  final at = [if (role.isNotEmpty) 'the $role post', if (employer.isNotEmpty) 'at $employer'].join(' ');
  bool has(String pattern) => RegExp(pattern).hasMatch(q);
  if (has(r'\bwhy\b.*\b(apply|applying|want|interest|join)')) {
    return QuestionGuide(
      asks: 'Why you want this job and this employer.',
      why: 'Panels shortlist people who show they chose them, not any job.',
      where: 'The advert, the employer\'s values page and the employer brief in Udyoga.',
      draft:
          'I am applying for ${at.isEmpty ? 'this post' : at} because ... '
          'What draws me to your organisation is ... In my current role I ...',
    );
  }
  if (has(r'\b(describe|give|tell)\b.*\b(time|example|situation|occasion)\b|\bexample\b')) {
    return const QuestionGuide(
      asks: 'One real example of something you did.',
      why: 'Examples are scored against the person specification; a clear one scores higher than a general claim.',
      where: 'Your stories in Prepare, and your work history.',
      draft: 'Situation: ... Task: ... What I did: ... Result: ...',
    );
  }
  if (has(r'\bvalues?\b')) {
    return const QuestionGuide(
      asks: 'How you live the employer\'s values at work.',
      why: 'Values-based recruitment: many NHS and care employers score this.',
      where: 'The employer\'s values (employer brief) and an example from your stories.',
      draft: 'The value that matters most to me is ... For example, ...',
    );
  }
  if (has(r'\b(right to work|visa|sponsor|work permit|immigration)\b')) {
    return const QuestionGuide(
      asks: 'Whether you may work in the country, and whether you need sponsorship.',
      why: 'Employers must check it by law; a wrong answer can end the application.',
      where: 'Your right-to-work details in Profile, or your visa or share code.',
    );
  }
  if (has(r'\b(convict|criminal|dbs|caution|disclos|barred)\b')) {
    return const QuestionGuide(
      asks: 'About criminal records, under the rules for this kind of job.',
      why: 'An honest answer is required; leaving something out can lead to dismissal later.',
      where: 'Your own records. Unspent and, for some jobs, spent convictions may need declaring.',
    );
  }
  if (has(r'\b(notice|start date|available|availability)\b')) {
    return const QuestionGuide(
      asks: 'When you could start.',
      why: 'It helps the employer plan; it rarely decides the shortlist.',
      where: 'Your contract (notice period).',
    );
  }
  if (has(r'\b(salary|pay|band|expect)\b')) {
    return const QuestionGuide(
      asks: 'The pay you expect or earn now.',
      why: 'It can set the starting point of an offer.',
      where: 'The advert\'s pay range and your pay details in Udyoga.',
    );
  }
  if (has(r'\b(gap|gaps|break)\b')) {
    return const QuestionGuide(
      asks: 'What you did during gaps between jobs.',
      why: 'NHS and care employers check the full history for safeguarding.',
      where: 'Your work history; Udyoga lists gaps of more than three months in Your answers.',
    );
  }
  if (has(r'\b(adjust|disabilit|access)\b')) {
    return const QuestionGuide(
      asks: 'Whether you need changes to the process (adjustments).',
      why: 'Employers must make reasonable adjustments; asking does not count against you.',
      where: 'Your own needs. You can answer "none" or say what helps.',
    );
  }
  if (has(r'\b(registration|registered|nmc|hcpc|gmc|pin)\b')) {
    return const QuestionGuide(
      asks: 'Your professional registration.',
      why: 'Registered roles cannot be offered without it.',
      where: 'Your regulator\'s register entry or certificate.',
    );
  }
  return QuestionGuide(
    asks: 'This form\'s own question: "$question".',
    why: 'Each answer is read by the shortlisting panel against the person specification.',
    where: 'The advert and person specification, your profile and your stories in Prepare.',
  );
}

/// The inventory on the candidate's records.
extension QuestionInventory on CareerBook {
  Future<List<FormQuestion>> formQuestions() =>
      (db.select(db.careerFormQuestions)..where((q) => q.deleted.not())).get();

  Future<List<FormAnswer>> formAnswers({String? groupId}) =>
      (db.select(db.careerFormAnswers)..where(
            (a) => a.deleted.not() & (groupId == null ? const Constant(true) : a.groupId.equals(groupId)),
          ))
          .get();

  Future<List<AnswerUse>> answerUses() =>
      (db.select(db.careerAnswerUses)..where((u) => u.deleted.not())).get();

  /// The groups, built from what is kept.
  Future<List<QuestionGroup>> questionGroups() async =>
      groupQuestions(await formQuestions(), await formAnswers());

  /// Keeps a question seen on a form and returns it. The same words for the
  /// same application (or the same portal and job) are one row; a new
  /// question joins the group of the most similar one, or starts its own.
  Future<FormQuestion> noteQuestion({
    required String question,
    String host = '',
    String employer = '',
    String? jobId,
    String? applicationId,
    int? wordLimit,
    int? charLimit,
    DateTime? at,
  }) async {
    final text = question.replaceAll(RegExp(r'\s+'), ' ').trim();
    final all = await formQuestions();
    final same = all.where(
      (q) =>
          q.question.toLowerCase() == text.toLowerCase() &&
          (applicationId != null ? q.applicationId == applicationId : q.host == host && q.jobId == jobId),
    );
    if (same.isNotEmpty) return same.first;
    final id = newId();
    final norm = normaliseQuestion(text);
    final group = closestGroup(groupQuestions(all, const []), text);
    final row = FormQuestion(
      id: id,
      hlc: '',
      deleted: false,
      question: text,
      normalised: norm,
      host: host,
      employer: employer,
      jobId: jobId,
      applicationId: applicationId,
      wordLimit: wordLimit,
      charLimit: charLimit,
      firstSeen: activityTime(at ?? DateTime.now()),
      groupId: group?.id ?? id,
    );
    await save(db.careerFormQuestions, row, id);
    return row;
  }

  /// Moves [questionId] into [groupId] (the person says two questions are
  /// the same), or into a group of its own when [groupId] is null.
  Future<void> regroupQuestion(String questionId, String? groupId) async {
    final q = await (db.select(db.careerFormQuestions)..where((x) => x.id.equals(questionId))).getSingle();
    await save(db.careerFormQuestions, q.copyWith(groupId: groupId ?? q.id), q.id);
  }

  /// Keeps an answer wording for [groupId] and returns its id: a new one,
  /// or [id] changed. A changed answer goes back to Suggested unless
  /// [status] says otherwise.
  Future<String> saveFormAnswer({
    required String groupId,
    required String length,
    required String body,
    String status = 'suggested',
    String origin = 'you',
    String? id,
    DateTime? at,
  }) async {
    final now = activityTime(at ?? DateTime.now());
    final old = id == null
        ? null
        : await (db.select(db.careerFormAnswers)..where((a) => a.id.equals(id))).getSingleOrNull();
    final rowId = old?.id ?? newId();
    await save(
      db.careerFormAnswers,
      FormAnswer(
        id: rowId,
        hlc: old?.hlc ?? '',
        deleted: false,
        groupId: groupId,
        length: answerLengths.contains(length) ? length : 'full',
        body: body.trim(),
        status: status,
        master: status == 'approved' && (old?.master ?? false),
        origin: origin,
        created: old?.created ?? now,
        changed: now,
      ),
      rowId,
    );
    return rowId;
  }

  /// Approves [answerId]. The first approved wording of its length in the
  /// group becomes the master.
  Future<void> approveFormAnswer(String answerId) async {
    final a = await (db.select(db.careerFormAnswers)..where((x) => x.id.equals(answerId))).getSingle();
    final others = await formAnswers(groupId: a.groupId);
    final hasMaster = others.any((o) => o.id != a.id && o.length == a.length && o.master);
    await save(db.careerFormAnswers, a.copyWith(status: 'approved', master: a.master || !hasMaster), a.id);
  }

  /// Makes [answerId] the group's master for its length (approving it), and
  /// the other wordings of that length not.
  Future<void> makeMasterAnswer(String answerId) async {
    final a = await (db.select(db.careerFormAnswers)..where((x) => x.id.equals(answerId))).getSingle();
    for (final o in await formAnswers(groupId: a.groupId)) {
      if (o.id != a.id && o.length == a.length && o.master) {
        await save(db.careerFormAnswers, o.copyWith(master: false), o.id);
      }
    }
    await save(db.careerFormAnswers, a.copyWith(master: true, status: 'approved'), a.id);
  }

  /// Deletes [answerId] and the record of where it was used, on every
  /// device (synced like any other change).
  Future<void> deleteFormAnswer(String answerId) async {
    for (final u in await answerUses()) {
      if (u.answerId == answerId) await remove(db.careerAnswerUses, u.id);
    }
    await remove(db.careerFormAnswers, answerId);
  }

  /// Deletes the question [questionId] and the record of answers used for
  /// it. When it was the last question of its group, the group's answers
  /// go too. Synced like any other change.
  Future<void> deleteFormQuestion(String questionId) async {
    final all = await formQuestions();
    final q = all.where((x) => x.id == questionId).firstOrNull;
    if (q == null) return;
    for (final u in await answerUses()) {
      if (u.questionId == questionId) await remove(db.careerAnswerUses, u.id);
    }
    await remove(db.careerFormQuestions, questionId);
    if (!all.any((x) => x.id != questionId && x.groupId == q.groupId)) {
      for (final a in await formAnswers(groupId: q.groupId)) {
        await deleteFormAnswer(a.id);
      }
    }
  }

  /// Notes that [applicationId] used [answerId] for [questionId].
  Future<void> recordAnswerUse({
    required String answerId,
    required String questionId,
    String? applicationId,
    DateTime? at,
  }) async {
    final id = newId();
    await save(
      db.careerAnswerUses,
      AnswerUse(
        id: id,
        hlc: '',
        deleted: false,
        answerId: answerId,
        questionId: questionId,
        applicationId: applicationId,
        at: activityTime(at ?? DateTime.now()),
      ),
      id,
    );
  }

  /// Each wording's uses and outcomes, by answer id. An application's
  /// outcome is read from its stage now, and from its interview events.
  Future<Map<String, WordingRecord>> wordingRecords() async {
    final uses = await answerUses();
    final apps = {
      for (final a in await (db.select(db.jobApplications)..where((a) => a.deleted.not())).get()) a.id: a,
    };
    final interviewed = {
      for (final e in await (db.select(
        db.jobEvents,
      )..where((e) => e.deleted.not() & e.kind.equals('interview'))).get())
        e.applicationId,
    };
    final out = <String, WordingRecord>{};
    for (final u in uses) {
      final a = u.applicationId == null ? null : apps[u.applicationId];
      final o = a == null
          ? UseOutcome.waiting
          : outcomeOf(Stage.of(a.stage), interviewed: interviewed.contains(a.id));
      final r = out[u.answerId] ?? const WordingRecord();
      out[u.answerId] = WordingRecord(
        used: r.used + 1,
        shortlisted: r.shortlisted + (o == UseOutcome.shortlisted ? 1 : 0),
        notShortlisted: r.notShortlisted + (o == UseOutcome.notShortlisted ? 1 : 0),
      );
    }
    return out;
  }
}
