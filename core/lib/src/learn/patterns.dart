import 'dart:math';

import 'observation.dart';

/// A pattern the user typed, matched in time that grows only in step with the
/// text. The language's own regular expressions can take minutes on a badly
/// chosen pattern; this one runs every possibility side by side (a Pike
/// machine) and can never do that.
///
/// It knows the everyday parts, `. \d \w \s \b ^ $ [a-z] | * + ? {2,5}`,
/// groups `( )` `(?: )` and named parts `(?<name> )`, and ignores upper and lower case. Look-around and back
/// references are refused with a plain message.
class SafePattern {
  SafePattern._(this.source, this._code, this.names);

  /// Compiles [source], or throws a [LearnException] saying what is wrong.
  factory SafePattern(String source) {
    if (source.trim().isEmpty) throw const LearnException('Type a pattern first.');
    if (source.length > maxLength) {
      throw const LearnException('That pattern is too long. Keep it under $maxLength characters.');
    }
    final parser = _Parser(source);
    final node = parser.parse();
    final code = _Compiler().program(node);
    return SafePattern._(source, code, List.unmodifiable(parser.names));
  }

  static const maxLength = 200, _maxCode = 600;

  final String source;
  final List<_Op> _code;

  /// The named parts, in order: `(?<amount>\d+)` gives "amount".
  final List<String> names;

  bool hasMatch(String text) => match(text) != null;

  /// The leftmost match's named parts ('' for one that took no part), or
  /// null when nothing matches. Only the first [Observation.maxText]
  /// characters are looked at.
  Map<String, String>? match(String text) {
    final chars = clip(text, Observation.maxText).runes.toList();
    final folded = [for (final c in chars) _fold(c)];
    final slots = names.length * 2;
    var now = <(int, List<int>)>[], next = <(int, List<int>)>[];
    // The position each instruction was last queued for, so each is tried at
    // most once per character whatever the pattern.
    final seen = List<int>.filled(_code.length, -1);
    List<int>? found;

    void add(List<(int, List<int>)> list, int pc, int at, List<int> caps) {
      if (seen[pc] == at) return;
      seen[pc] = at;
      switch (_code[pc]) {
        case _Jump(:final to):
          add(list, to, at, caps);
        case _Split(:final first, :final second):
          add(list, first, at, caps);
          add(list, second, at, caps);
        case _Save(:final slot):
          add(list, pc + 1, at, [...caps]..[slot] = at);
        case _Edge(:final kind):
          final ok = switch (kind) {
            _EdgeKind.start =>
              at == 0 || chars[at - 1] == 10 || (chars[at - 1] == 13 && at < chars.length && chars[at] != 10),
            _EdgeKind.end => at == chars.length || chars[at] == 10 || chars[at] == 13,
            _EdgeKind.word => (at > 0 && _isWord(chars[at - 1])) != (at < chars.length && _isWord(chars[at])),
          };
          if (ok) add(list, pc + 1, at, caps);
        case _Take() || _Match():
          list.add((pc, caps));
      }
    }

    for (var at = 0; at <= chars.length; at++) {
      if (found == null) add(now, 0, at, List.filled(slots, -1));
      if (now.isEmpty && found != null) break;
      for (final (pc, caps) in now) {
        final op = _code[pc];
        if (op is _Match) {
          found = caps;
          break; // The rest are less preferred.
        }
        if (at < chars.length && (op as _Take).takes(chars[at], folded[at])) add(next, pc + 1, at + 1, caps);
      }
      (now, next) = (next, now..clear());
    }
    if (found == null) return null;
    final caps = found;
    return {
      for (final (i, name) in names.indexed)
        name: caps[2 * i] < 0 || caps[2 * i + 1] < 0
            ? ''
            : String.fromCharCodes(chars.sublist(caps[2 * i], caps[2 * i + 1])),
    };
  }
}

int _fold(int c) {
  if (c < 128) return c >= 65 && c <= 90 ? c + 32 : c;
  final lower = String.fromCharCode(c).toLowerCase().runes;
  return lower.length == 1 ? lower.first : c;
}

bool _isDigit(int c) => c >= 48 && c <= 57;
bool _isSpace(int c) => c == 32 || (c >= 9 && c <= 13) || c == 0xa0;

/// Letters of any language: everything past ASCII except its spaces and marks.
bool _isWord(int c) =>
    _isDigit(c) ||
    c == 95 ||
    (_fold(c) >= 97 && _fold(c) <= 122) ||
    (c >= 0xc0 && !(c >= 0x2000 && c < 0x2c00));

// The program.

sealed class _Op {
  const _Op();
}

class _Take extends _Op {
  const _Take(this.takes);

  /// Given the character as it is and in lower case.
  final bool Function(int c, int folded) takes;
}

class _Jump extends _Op {
  const _Jump(this.to);
  final int to;
}

class _Split extends _Op {
  const _Split(this.first, this.second);
  final int first, second;
}

class _Save extends _Op {
  const _Save(this.slot);
  final int slot;
}

enum _EdgeKind { start, end, word }

class _Edge extends _Op {
  const _Edge(this.kind);
  final _EdgeKind kind;
}

class _Match extends _Op {
  const _Match();
}

// The pattern as read.

sealed class _Node {
  const _Node();
}

class _One extends _Node {
  const _One(this.op);
  final _Op op;
}

class _All extends _Node {
  const _All(this.parts);
  final List<_Node> parts;
}

class _Any extends _Node {
  const _Any(this.parts);
  final List<_Node> parts;
}

class _Group extends _Node {
  const _Group(this.index, this.inner);
  final int index;
  final _Node inner;
}

class _Repeat extends _Node {
  const _Repeat(this.inner, this.min, this.max, this.greedy);
  final _Node inner;
  final int min;
  final int? max;
  final bool greedy;
}

class _Compiler {
  final _code = <_Op>[];
  var _visits = 0;

  List<_Op> program(_Node node) {
    _emit(node);
    _code.add(const _Match());
    return _code;
  }

  void _emit(_Node node) {
    // Counted repeats inside each other multiply, so both the program and
    // the work of writing it are capped.
    if (++_visits > 5000 || _code.length > SafePattern._maxCode) {
      throw const LearnException('That pattern repeats too much. Use smaller numbers.');
    }
    switch (node) {
      case _One(:final op):
        _code.add(op);
      case _All(:final parts):
        parts.forEach(_emit);
      case _Group(:final index, :final inner):
        _code.add(_Save(index * 2));
        _emit(inner);
        _code.add(_Save(index * 2 + 1));
      case _Any(:final parts):
        final exits = <int>[];
        for (final (i, part) in parts.indexed) {
          if (i == parts.length - 1) {
            _emit(part);
            break;
          }
          final split = _hole();
          _emit(part);
          exits.add(_hole());
          _code[split] = _Split(split + 1, _code.length);
        }
        for (final e in exits) {
          _code[e] = _Jump(_code.length);
        }
      case _Repeat(:final inner, min: final least, max: final most, :final greedy):
        for (var i = 0; i < least; i++) {
          _emit(inner);
        }
        if (most == null) {
          final split = _hole();
          _emit(inner);
          _code.add(_Jump(split));
          _code[split] = _choice(split + 1, _code.length, greedy);
          return;
        }
        final splits = <int>[];
        for (var i = least; i < most; i++) {
          splits.add(_hole());
          _emit(inner);
        }
        for (final s in splits) {
          _code[s] = _choice(s + 1, _code.length, greedy);
        }
    }
  }

  /// Room for a jump whose target is not known yet.
  int _hole() {
    _code.add(const _Match());
    return _code.length - 1;
  }

  _Split _choice(int go, int skip, bool greedy) => greedy ? _Split(go, skip) : _Split(skip, go);
}

class _Parser {
  _Parser(String source) : _s = source.runes.toList();

  final List<int> _s;
  final names = <String>[];
  var _i = 0;

  static final _name = RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,29}$');
  static const _end = LearnException('That pattern stops too early.');

  _Node parse() {
    final node = _either();
    if (_i < _s.length) throw const LearnException('There is a ")" too many in that pattern.');
    return node;
  }

  bool _at(String c) => _i < _s.length && _s[_i] == c.codeUnitAt(0);

  bool _eat(String c) {
    if (!_at(c)) return false;
    _i++;
    return true;
  }

  int _next() => _i < _s.length ? _s[_i++] : throw _end;

  _Node _either() {
    final parts = [_sequence()];
    while (_eat('|')) {
      parts.add(_sequence());
    }
    return parts.length == 1 ? parts.single : _Any(parts);
  }

  _Node _sequence() {
    final parts = <_Node>[];
    while (_i < _s.length && !_at('|') && !_at(')')) {
      parts.add(_repeated(_atom()));
    }
    return _All(parts);
  }

  _Node _repeated(_Node node) {
    final int least;
    final int? most;
    if (_eat('*')) {
      (least, most) = (0, null);
    } else if (_eat('+')) {
      (least, most) = (1, null);
    } else if (_eat('?')) {
      (least, most) = (0, 1);
    } else if (_eat('{')) {
      least = _number();
      most = _eat(',') ? (_at('}') ? null : _number()) : least;
      if (!_eat('}')) throw const LearnException('Write repeats like {3} or {2,5}.');
      if (most != null && most < least) {
        throw const LearnException('In {2,5} the first number is the smaller one.');
      }
    } else {
      return node;
    }
    final greedy = !_eat('?');
    if (_at('*') || _at('+') || _at('?') || _at('{')) {
      throw const LearnException('That pattern has two repeats in a row.');
    }
    return _Repeat(node, least, most, greedy);
  }

  int _number() {
    var n = 0, digits = 0;
    while (_i < _s.length && _isDigit(_s[_i])) {
      n = min(n * 10 + _s[_i++] - 48, 1000);
      digits++;
    }
    if (digits == 0) throw const LearnException('Write repeats like {3} or {2,5}.');
    if (n > 100) throw const LearnException('A pattern can repeat something at most 100 times.');
    return n;
  }

  _Node _atom() {
    final c = _next();
    switch (String.fromCharCode(c)) {
      case '(':
        return _group();
      case '[':
        return _One(_Take(_set()));
      case '.':
        return _One(_Take((c, _) => c != 10 && c != 13));
      case '^':
        return const _One(_Edge(_EdgeKind.start));
      case r'$':
        return const _One(_Edge(_EdgeKind.end));
      case '*' || '+' || '?' || '{':
        throw const LearnException('A repeat needs something before it.');
      case r'\':
        final e = _next();
        if (e == 98) return const _One(_Edge(_EdgeKind.word)); // \b
        return _One(_Take(_shorthand(e) ?? _literal(_escaped(e))));
      default:
        return _One(_Take(_literal(c)));
    }
  }

  _Node _group() {
    if (!_eat('?')) {
      final inner = _either();
      if (!_eat(')')) throw const LearnException('A "(" is not closed in that pattern.');
      return inner;
    }
    int? index;
    if (_eat('<')) {
      final name = StringBuffer();
      while (_i < _s.length && !_at('>')) {
        name.writeCharCode(_next());
      }
      if (!_eat('>') || !_name.hasMatch('$name')) {
        throw const LearnException('Name a part like (?<amount>...), with letters and digits only.');
      }
      if (names.contains('$name')) throw LearnException('Two parts are both called "$name".');
      index = names.length;
      names.add('$name');
    } else if (!_eat(':')) {
      throw const LearnException('Look-ahead and look-behind are not supported in patterns.');
    }
    final inner = _either();
    if (!_eat(')')) throw const LearnException('A "(" is not closed in that pattern.');
    return index == null ? inner : _Group(index, inner);
  }

  bool Function(int, int) _set() {
    final not = _eat('^');
    final tests = <bool Function(int, int)>[];
    var first = true;
    while (first || !_at(']')) {
      first = false;
      var from = _next();
      if (from == 92) {
        final e = _next();
        final short = _shorthand(e);
        if (short != null) {
          tests.add(short);
          continue;
        }
        from = _escaped(e);
      }
      if (_at('-') && _i + 1 < _s.length && _s[_i + 1] != 93) {
        _i++;
        var to = _next();
        if (to == 92) to = _escaped(_next());
        if (to < from) throw const LearnException('A range like [a-z] must run upwards.');
        tests.add((c, f) => (c >= from && c <= to) || (f >= from && f <= to) || _upperIn(f, from, to));
      } else {
        tests.add(_literal(from));
      }
    }
    _i++;
    return (c, f) => tests.any((t) => t(c, f)) != not;
  }

  /// Whether the capital of an ASCII letter is in the range, for [A-Z].
  static bool _upperIn(int f, int from, int to) => f >= 97 && f <= 122 && f - 32 >= from && f - 32 <= to;

  static bool Function(int, int) _literal(int want) {
    final folded = _fold(want);
    return (c, f) => c == want || f == folded;
  }

  static bool Function(int, int)? _shorthand(int e) => switch (String.fromCharCode(e)) {
    'd' => (c, _) => _isDigit(c),
    'D' => (c, _) => !_isDigit(c),
    'w' => (c, _) => _isWord(c),
    'W' => (c, _) => !_isWord(c),
    's' => (c, _) => _isSpace(c),
    'S' => (c, _) => !_isSpace(c),
    _ => null,
  };

  static int _escaped(int e) {
    final s = String.fromCharCode(e);
    if (s == 'n') return 10;
    if (s == 't') return 9;
    if (s == 'r') return 13;
    if (_isDigit(e)) throw const LearnException('Back references like \\1 are not supported in patterns.');
    if (_fold(e) >= 97 && _fold(e) <= 122) throw LearnException('"\\$s" is not supported in patterns.');
    return e;
  }
}
