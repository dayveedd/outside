import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../data/models/lesson.dart';

enum HybridInferenceMode {
  preferOnDevice,
  onlyOnDevice,
  onlyInCloud,
}

enum InferenceSource {
  onDevice,
  inCloud,
}

enum LessonLensType {
  quickTakeaway,
  devilsAdvocate,
  liveWorldContext,
}

class OnDeviceEngineStatus {
  final bool available;
  final String engine;
  final String platform;
  final String detail;

  const OnDeviceEngineStatus({
    required this.available,
    required this.engine,
    required this.platform,
    required this.detail,
  });

  factory OnDeviceEngineStatus.unknown() => const OnDeviceEngineStatus(
        available: false,
        engine: 'Checking...',
        platform: 'unknown',
        detail: 'Checking on-device model availability...',
      );
}

class HybridAIResult {
  final String text;
  final InferenceSource source;
  final String engine;
  final int latencyMs;
  final String? fallbackReason;

  const HybridAIResult({
    required this.text,
    required this.source,
    required this.engine,
    required this.latencyMs,
    this.fallbackReason,
  });

  bool get isOnDevice => source == InferenceSource.onDevice;
}

class BlindspotBridgeResult {
  final List<String> extractedThemes;
  final String favoriteDomain;
  final String blindspotDomain;
  final Lesson bridgeLesson;
  final HybridAIResult stage1Meta;
  final HybridAIResult stage2Meta;

  const BlindspotBridgeResult({
    required this.extractedThemes,
    required this.favoriteDomain,
    required this.blindspotDomain,
    required this.bridgeLesson,
    required this.stage1Meta,
    required this.stage2Meta,
  });
}

class HybridDailyLessonResult {
  final Lesson lesson;
  final HybridAIResult meta;

  const HybridDailyLessonResult({
    required this.lesson,
    required this.meta,
  });
}

class HybridAIException implements Exception {
  final String message;
  const HybridAIException(this.message);

  @override
  String toString() => message;
}

class HybridAIService {
  static final HybridAIService _instance = HybridAIService._internal();
  factory HybridAIService() => _instance;
  HybridAIService._internal();

  static const MethodChannel _channel =
      MethodChannel('com.outside.outside/hybrid_ai');

  static const String defaultCloudModel = 'gemini-3.8-flash';

  final ValueNotifier<HybridInferenceMode> modeNotifier =
      ValueNotifier<HybridInferenceMode>(HybridInferenceMode.preferOnDevice);

  final ValueNotifier<OnDeviceEngineStatus> statusNotifier =
      ValueNotifier<OnDeviceEngineStatus>(OnDeviceEngineStatus.unknown());

  final Map<String, HybridAIResult> _fallbackLessonMeta = {};
  FirebaseApp? _cloudApp;

  HybridAIResult? getFallbackLessonMeta(String lessonId) =>
      _fallbackLessonMeta[lessonId];

  HybridInferenceMode get preferredMode => modeNotifier.value;

  set preferredMode(HybridInferenceMode mode) {
    modeNotifier.value = mode;
  }

  Future<OnDeviceEngineStatus> initialize({FirebaseApp? cloudApp}) async {
    _cloudApp = cloudApp;
    return checkOnDeviceStatus();
  }

  /// Runs a Firebase AI Logic cloud call against the configured FirebaseApp.
  /// Tries Agent Platform Gemini API (Vertex AI) first when using the Blaze
  /// sandbox app, and seamlessly falls back to Gemini Developer API if needed.
  Future<GenerateContentResponse> _generateWithCloudFallback({
    required List<Content> prompt,
    GenerationConfig? generationConfig,
    Content? systemInstruction,
    List<Tool>? tools,
  }) async {
    final app = _cloudApp ?? Firebase.app();
    final providers = _cloudApp != null
        ? [
            () => FirebaseAI.agentPlatform(app: app),
            () => FirebaseAI.googleAI(app: app),
          ]
        : [
            () => FirebaseAI.googleAI(app: app),
            () => FirebaseAI.agentPlatform(app: app),
          ];

    Object? lastError;
    for (final buildProvider in providers) {
      try {
        final model = buildProvider().generativeModel(
          model: defaultCloudModel,
          generationConfig: generationConfig,
          systemInstruction: systemInstruction,
          tools: tools,
        );
        return await model.generateContent(prompt);
      } catch (e) {
        lastError = e;
        debugPrint('FirebaseAI provider attempt failed ($e); trying next provider...');
      }
    }
    throw lastError ?? const HybridAIException('Cloud generation failed.');
  }

  Future<OnDeviceEngineStatus> checkOnDeviceStatus() async {
    if (kIsWeb) {
      const status = OnDeviceEngineStatus(
        available: false,
        engine: 'Gemini Cloud ($defaultCloudModel)',
        platform: 'web',
        detail: 'Web client using Firebase AI Logic cloud inference.',
      );
      statusNotifier.value = status;
      return status;
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'checkOnDeviceStatus',
      );
      if (raw != null) {
        final status = OnDeviceEngineStatus(
          available: raw['available'] == true,
          engine: (raw['engine'] as String?) ?? 'Unknown Engine',
          platform: (raw['platform'] as String?) ??
              (Platform.isIOS ? 'ios' : 'android'),
          detail: (raw['detail'] as String?) ?? '',
        );
        statusNotifier.value = status;
        return status;
      }
    } on PlatformException catch (e) {
      debugPrint('HybridAIService status check error: ${e.message}');
    } on MissingPluginException {
      debugPrint('HybridAIService native channel unavailable (test/desktop).');
    }

    final fallbackStatus = OnDeviceEngineStatus(
      available: false,
      engine: 'Gemini Cloud ($defaultCloudModel)',
      platform: kIsWeb ? 'web' : Platform.operatingSystem,
      detail: 'On-device model unavailable; Firebase AI Logic cloud fallback active.',
    );
    statusNotifier.value = fallbackStatus;
    return fallbackStatus;
  }

  /// Core hybrid inference entrypoint.
  /// - Android: delegates to native Firebase AI Logic (`firebase-ai-ondevice` with
  ///   `OnDeviceConfig(mode = InferenceMode.PREFER_ON_DEVICE)`), routing between
  ///   Gemini Nano (AICore) and Gemini Cloud automatically.
  /// - iOS: delegates to native Apple Foundation Models (`SystemLanguageModel`)
  ///   and transparently falls back to Firebase AI Logic (`firebase_ai`) in the cloud.
  Future<HybridAIResult> generateHybridText({
    required String prompt,
    String? systemInstruction,
    HybridInferenceMode? modeOverride,
    bool useGoogleSearch = false,
  }) async {
    final effectiveMode = modeOverride ?? modeNotifier.value;

    // Grounded web search always requires cloud inference via Firebase AI Logic.
    if (useGoogleSearch || effectiveMode == HybridInferenceMode.onlyInCloud) {
      return _runCloudInference(
        prompt: prompt,
        systemInstruction: systemInstruction,
        useGoogleSearch: useGoogleSearch,
        fallbackReason: useGoogleSearch
            ? 'Live web grounding requires Cloud Gemini'
            : 'Cloud-only mode selected',
      );
    }

    // Attempt native hybrid / on-device inference first.
    if (!kIsWeb) {
      try {
        final nativeResult = await _channel.invokeMapMethod<String, dynamic>(
          'generateHybridContent',
          {
            'prompt': prompt,
            'systemInstruction': systemInstruction,
            'mode': _modeToWireString(effectiveMode),
            'cloudModel': defaultCloudModel,
          },
        );

        if (nativeResult != null) {
          final text = (nativeResult['text'] as String? ?? '').trim();
          final sourceStr =
              (nativeResult['inferenceSource'] as String?) ?? 'IN_CLOUD';
          final engine = (nativeResult['engine'] as String?) ??
              'Gemini Cloud ($defaultCloudModel)';
          final latencyMs = (nativeResult['latencyMs'] as num?)?.toInt() ?? 0;

          if (text.isNotEmpty) {
            return HybridAIResult(
              text: text,
              source: sourceStr == 'ON_DEVICE'
                  ? InferenceSource.onDevice
                  : InferenceSource.inCloud,
              engine: engine,
              latencyMs: latencyMs,
            );
          }
        }
      } on PlatformException catch (e) {
        if (effectiveMode == HybridInferenceMode.onlyOnDevice) {
          throw HybridAIException(
            e.message ??
                'On-device model is unavailable on this device. Switch to Auto (Hybrid) to allow cloud fallback.',
          );
        }
        return _runCloudInference(
          prompt: prompt,
          systemInstruction: systemInstruction,
          fallbackReason: e.message ?? 'On-device model unavailable',
        );
      } on MissingPluginException {
        if (effectiveMode == HybridInferenceMode.onlyOnDevice) {
          throw const HybridAIException(
            'On-device AI channel is not available on this platform.',
          );
        }
      }
    }

    if (effectiveMode == HybridInferenceMode.onlyOnDevice) {
      throw const HybridAIException(
        'On-device inference is not supported on this platform.',
      );
    }

    return _runCloudInference(
      prompt: prompt,
      systemInstruction: systemInstruction,
      fallbackReason: 'Fallback to Firebase AI Logic cloud',
    );
  }

  Future<HybridAIResult> _runCloudInference({
    required String prompt,
    String? systemInstruction,
    bool useGoogleSearch = false,
    String? fallbackReason,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final response = await _generateWithCloudFallback(
        prompt: [Content.text(prompt)],
        systemInstruction:
            systemInstruction != null ? Content.system(systemInstruction) : null,
        tools: useGoogleSearch ? [Tool.googleSearch()] : null,
      );
      stopwatch.stop();

      final text = (response.text ?? '').trim();
      if (text.isEmpty) {
        throw const HybridAIException('Received an empty response from Gemini.');
      }

      return HybridAIResult(
        text: text,
        source: InferenceSource.inCloud,
        engine: useGoogleSearch
            ? 'Gemini Cloud + Search'
            : 'Gemini Cloud ($defaultCloudModel)',
        latencyMs: stopwatch.elapsedMilliseconds,
        fallbackReason: fallbackReason,
      );
    } catch (e) {
      stopwatch.stop();
      if (e is HybridAIException) rethrow;
      throw HybridAIException(
        'Cloud inference failed. Check your connection or Firebase AI Logic setup. ($e)',
      );
    }
  }

  /// Feature A: Private Socratic Reflection Coach (PREFER_ON_DEVICE)
  /// Keeps intimate user reflections on-device whenever Gemini Nano or Apple
  /// Foundation Models is available.
  Future<HybridAIResult> generateSocraticReflection({
    required String reflectionPrompt,
    required String userReflection,
    String? lessonContext,
  }) {
    final systemInstruction =
        'You are Outside\'s private Socratic reflection coach. Keep responses warm, concise, and intellectually curious. '
        'Respond in 2 short sentences max: (1) briefly mirror the core insight in the user\'s reflection, and '
        '(2) ask one gentle, thought-provoking follow-up question that widens their perspective. Never lecture.';

    final prompt = '''
Lesson context: ${lessonContext ?? 'Daily perspective lesson'}
Reflection prompt: $reflectionPrompt
User's private reflection: $userReflection

Give a 2-sentence Socratic nudge.
''';

    return generateHybridText(
      prompt: prompt,
      systemInstruction: systemInstruction,
    );
  }

  /// Feature B: AI Lesson Lens
  /// - quickTakeaway & devilsAdvocate -> PREFER_ON_DEVICE (instant, offline-ready)
  /// - liveWorldContext -> ONLY_IN_CLOUD with Google Search grounding
  Future<HybridAIResult> generateLessonLens({
    required Lesson lesson,
    required LessonLensType lensType,
  }) {
    switch (lensType) {
      case LessonLensType.quickTakeaway:
        return generateHybridText(
          systemInstruction:
              'You distill ideas into crystal-clear micro-learning summaries. Be vivid, concise, and memorable.',
          prompt: '''
Lesson Category: ${lesson.category}
Hook: ${lesson.hook}
Idea: ${lesson.idea}

Provide:
1. A 1-sentence "Explain Like I'm 5" takeaway.
2. One fresh, everyday analogy not already in the text.
Keep the entire response under 85 words.
''',
        );

      case LessonLensType.devilsAdvocate:
        return generateHybridText(
          systemInstruction:
              'You are a sharp, fair-minded intellectual sparring partner helping users break cognitive echo chambers.',
          prompt: '''
Lesson Category: ${lesson.category}
Hook: ${lesson.hook}
Idea: ${lesson.idea}
Why It Matters: ${lesson.whyItMatters}

Play devil's advocate in 2-3 punchy sentences: what is the strongest counterargument, edge case, or nuance that challenges this idea?
''',
        );

      case LessonLensType.liveWorldContext:
        return generateHybridText(
          modeOverride: HybridInferenceMode.onlyInCloud,
          useGoogleSearch: true,
          systemInstruction:
              'You connect timeless ideas to real-world current events and cultural moments using verified web context.',
          prompt: '''
Lesson Category: ${lesson.category}
Hook: ${lesson.hook}
Idea: ${lesson.idea}

In 3 concise sentences, share a real-world example, recent trend, or notable case study that shows this concept playing out in the world today.
''',
        );
    }
  }

  /// Feature C (Killer Feature): 2-Stage Privacy-Preserving Blindspot Bridge
  /// Stage 1 (On-Device Preferred): Extracts anonymized curiosity themes from
  ///   private reflections locally so raw journal text never leaves the device.
  /// Stage 2 (Cloud Structured JSON): Uses ONLY the anonymized themes + blindspot
  ///   domain to synthesize a custom "Bridge Lesson" connecting what the user
  ///   loves with a domain they have been avoiding.
  Future<BlindspotBridgeResult> generateBlindspotBridge({
    required List<String> completedCategories,
    required List<String> recentReflections,
    required List<String> allCategories,
  }) async {
    // Determine favorite & blindspot categories locally in Dart
    final counts = <String, int>{};
    for (final cat in allCategories) {
      counts[cat] = 0;
    }
    for (final cat in completedCategories) {
      counts[cat] = (counts[cat] ?? 0) + 1;
    }

    final sortedDesc = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final favoriteDomain = sortedDesc.isNotEmpty && sortedDesc.first.value > 0
        ? sortedDesc.first.key
        : 'Cognitive Science';
    final blindspotDomain = sortedDesc.length > 1
        ? sortedDesc.last.key
        : 'Arts & Craft';

    // Stage 1: Privacy-preserving local theme extraction
    final reflectionBlock = recentReflections.isEmpty
        ? 'No journal notes yet; user has mostly explored $favoriteDomain.'
        : recentReflections.take(5).map((r) => '- $r').join('\n');

    final stage1Result = await generateHybridText(
      systemInstruction:
          'You are a privacy-preserving local analyzer. Extract ONLY 3 short, abstract intellectual curiosity tags '
          '(2-4 words each, comma-separated) from the user\'s reflections. Strip all names, personal details, and raw quotes. '
          'Output ONLY the 3 comma-separated tags and nothing else.',
      prompt: '''
User's private reflections (process locally):
$reflectionBlock

Output 3 anonymized curiosity tags separated by commas:
''',
    );

    final extractedThemes = stage1Result.text
        .split(RegExp(r'[,\n•\-]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s.length <= 40)
        .take(3)
        .toList();

    final safeThemes = extractedThemes.isNotEmpty
        ? extractedThemes
        : ['Systems Thinking', 'Human Behavior', 'Hidden Patterns'];

    // Stage 2: Cloud Structured JSON generation of a custom Bridge Lesson
    final stage2Stopwatch = Stopwatch()..start();
    final lessonSchema = Schema.object(
      properties: {
        'category': Schema.string(),
        'hook': Schema.string(),
        'idea': Schema.string(),
        'whyItMatters': Schema.string(),
        'everydayExample': Schema.string(),
        'reflectionPrompt': Schema.string(),
        'readTimeMinutes': Schema.integer(),
      },
    );

    final stage2Prompt = '''
Anonymized curiosity themes (extracted on-device): ${safeThemes.join(', ')}
Reader's comfort-zone domain: $favoriteDomain
Reader's echo-chamber blindspot domain: $blindspotDomain

Create a custom Bridge Lesson whose category is "$favoriteDomain × $blindspotDomain" that uses the reader's curiosity in $favoriteDomain as a surprising doorway into $blindspotDomain.
- hook: 1-2 punchy sentences
- idea: 2 crisp paragraphs explaining the cross-disciplinary concept
- whyItMatters: 1 concise paragraph on how this expands perspective
- everydayExample: 1 relatable modern real-world example
- reflectionPrompt: 1 thought-provoking reflection question
- readTimeMinutes: 3
''';

    final stage2Response = await _generateWithCloudFallback(
      prompt: [Content.text(stage2Prompt)],
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: lessonSchema,
        temperature: 0.85,
      ),
      systemInstruction: Content.system(
        'You are a master cross-disciplinary educator for Outside, a micro-learning app that breaks cognitive echo chambers. '
        'Write a captivating, witty, accessible custom Bridge Lesson connecting a reader\'s favorite domain to their blindspot domain.',
      ),
    );
    stage2Stopwatch.stop();

    final rawJson = (stage2Response.text ?? '').trim();
    if (rawJson.isEmpty) {
      throw const HybridAIException(
        'Cloud Gemini returned an empty Bridge Lesson.',
      );
    }

    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final today = DateTime.now().toUtc();
    final dateStr =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    final bridgeLesson = Lesson(
      id: 'bridge_${DateTime.now().millisecondsSinceEpoch}',
      publishDate: dateStr,
      category:
          (decoded['category'] as String?) ?? '$favoriteDomain × $blindspotDomain',
      hook: (decoded['hook'] as String?) ?? '',
      idea: (decoded['idea'] as String?) ?? '',
      whyItMatters: (decoded['whyItMatters'] as String?) ?? '',
      everydayExample: (decoded['everydayExample'] as String?) ?? '',
      reflectionPrompt: (decoded['reflectionPrompt'] as String?) ?? '',
      readTimeMinutes: (decoded['readTimeMinutes'] as num?)?.toInt() ?? 3,
    );

    final stage2Meta = HybridAIResult(
      text: bridgeLesson.hook,
      source: InferenceSource.inCloud,
      engine: 'Gemini Cloud ($defaultCloudModel • JSON)',
      latencyMs: stage2Stopwatch.elapsedMilliseconds,
    );

    return BlindspotBridgeResult(
      extractedThemes: safeThemes,
      favoriteDomain: favoriteDomain,
      blindspotDomain: blindspotDomain,
      bridgeLesson: bridgeLesson,
      stage1Meta: stage1Result,
      stage2Meta: stage2Meta,
    );
  }

  /// Option A (PREFER_IN_CLOUD): Self-Healing Multi-Perspective Daily Lesson Pool
  /// Triggered when Firestore has no scheduled lessons for today (or offline).
  /// - Online (PREFER_IN_CLOUD): Calls Firebase AI Logic (`gemini-3.8-flash`) with
  ///   strict structured JSON schema to generate 3 random cross-disciplinary
  ///   perspectives with real `exploreMore` reference links (matching Cloud Functions).
  /// - Offline / Cloud Failure / On-Device Only: Automatically falls back to
  ///   Apple Foundation Models (iOS) or Gemini Nano (Android) to generate a concise
  ///   offline daily edition locally with tight hook formatting.
  Future<List<Lesson>> generateDailyLessonPoolFallback(
    String dateStr,
  ) async {
    const domainTemplates = <String, List<String>>{
      'Gaming & Play': [
        'Emergent gameplay and unscripted player creativity',
        'The psychology of easter eggs and secret rooms in game worlds',
        'Finite vs infinite games: Playing to win vs playing to keep playing',
        'The Ludic Loop: Why simple loops captivate human attention',
      ],
      'Arts & Craft': [
        'Kintsugi and finding value in golden repairs (Wabi-Sabi)',
        'Brutalism vs Art Deco: How architectural spaces shape human emotion',
        'The mathematics of origami and space satellite solar panels',
        'Typography as the invisible architecture of language',
      ],
      'Social Dynamics': [
        "Dunbar's number and the cognitive limit of genuine friendships",
        'Third Places: Why coffee shops and community spaces keep cities sane',
        'Social contagion and how behaviors spread like wildfire',
        'The psychology of internet memes and modern digital folklore',
      ],
      'Science & Nature': [
        'Biomimicry: Brilliant technologies copied directly from animals and plants',
        'Mycelial networks: The underground communication web of forests',
        'Deep ocean bioluminescence and alien ecosystems on Earth',
        'Circadian rhythms and how modern light altered human biology',
      ],
      'Cognitive Science': [
        'The Paradox of Choice: Why having 100 options paralyzes us',
        'The Illusory Truth Effect: How repetition tricks our brain into belief',
        'Flow state neurochemistry and the conditions for effortless focus',
        'Inversion thinking: Solving problems by focusing on what to avoid',
      ],
      'Music & Sound': [
        'The neurology of earworms: Why songs get trapped on a cognitive loop',
        'Acoustic resonance, binaural perception, and spatial sound',
        'How Brian Eno invented ambient music while recovering in a hospital bed',
        'Microtonal scales and cultural emotions unfamiliar to western tuning',
      ],
      'Everyday Oddities': [
        'Accidental inventions: How kitchen and laboratory mistakes changed the world',
        'Why the QWERTY keyboard layout was built to prevent mechanical jamming',
        'The sociology of quirky hobbies and obsessive micro-communities',
        'Lost cultural traditions that were surprisingly practical',
      ],
      'Philosophy & Mind': [
        'The Ship of Theseus: How you remain yourself while every cell changes',
        'The Dichotomy of Control: Finding clarity in a noisy information stream',
        "The Map is Not the Territory: Alfred Korzybski's cognitive trap",
        'Absurdism and the liberating freedom of creating your own meaning',
      ],
    };

    final rng = Random();
    final shuffledKeys = domainTemplates.keys.toList()..shuffle(rng);
    final selectedTopics = shuffledKeys.take(3).map((cat) {
      final subthemes = domainTemplates[cat]!;
      return (cat, subthemes[rng.nextInt(subthemes.length)]);
    }).toList();

    final docIds = [dateStr, '${dateStr}_2', '${dateStr}_3'];
    final currentMode = modeNotifier.value;

    // 1. PREFER_IN_CLOUD: Try Firebase AI Logic Cloud first unless user forced On-Device Only
    if (currentMode != HybridInferenceMode.onlyOnDevice) {
      final stopwatch = Stopwatch()..start();
      try {
        final poolSchema = Schema.object(
          properties: {
            'lessons': Schema.array(
              items: Schema.object(
                properties: {
                  'category': Schema.string(),
                  'hook': Schema.string(),
                  'idea': Schema.string(),
                  'whyItMatters': Schema.string(),
                  'everydayExample': Schema.string(),
                  'reflectionPrompt': Schema.string(),
                  'exploreMore': Schema.array(items: Schema.string()),
                  'readTimeMinutes': Schema.integer(),
                },
              ),
            ),
          },
        );

        final topicPromptList = selectedTopics
            .asMap()
            .entries
            .map((e) => '${e.key + 1}. Category: "${e.value.$1}" — Theme: "${e.value.$2}"')
            .join('\n');

        final response = await _generateWithCloudFallback(
          prompt: [
            Content.text('''
Generate a daily pool of 3 distinct eye-opening Outside lessons for date $dateStr covering these 3 subject matters:
$topicPromptList

For EACH lesson in the "lessons" array:
- category: exact category name above
- hook: a punchy, curious 1-2 sentence hook (STRICTLY under 28 words)
- idea: 2 engaging paragraphs explaining the concept clearly with vivid examples
- whyItMatters: 1-2 concise paragraphs on how this shifts everyday perspective
- everydayExample: a relatable modern real-world scenario
- reflectionPrompt: a thought-provoking journaling prompt
- exploreMore: 2 real, valid reference URLs (e.g. https://en.wikipedia.org/wiki/... or established academic/cultural articles) directly related to the topic
- readTimeMinutes: 3
'''),
          ],
          generationConfig: GenerationConfig(
            responseMimeType: 'application/json',
            responseSchema: poolSchema,
            temperature: 0.9,
          ),
          systemInstruction: Content.system(
            'You are a master cross-disciplinary educator and storyteller for Outside, a micro-learning mobile app designed to broaden horizons and break cognitive echo chambers. Keep the voice witty, curious, intellectually refreshing, and accessible.',
          ),
        );
        stopwatch.stop();

        final rawJson = (response.text ?? '').trim();
        if (rawJson.isNotEmpty) {
          final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
          final rawLessons = (decoded['lessons'] as List<dynamic>? ?? []);
          final lessons = <Lesson>[];

          for (int i = 0; i < rawLessons.length && i < 3; i++) {
            final item = rawLessons[i] as Map<String, dynamic>;
            final lessonId = docIds[i];
            final fallbackCat = selectedTopics[i].$1;
            final rawLinks = (item['exploreMore'] as List<dynamic>? ?? [])
                .map((e) => e.toString().trim())
                .where((u) => u.startsWith('https://'))
                .toList();

            final lesson = Lesson(
              id: lessonId,
              publishDate: dateStr,
              category: (item['category'] as String?) ?? fallbackCat,
              hook: (item['hook'] as String?) ?? '',
              idea: (item['idea'] as String?) ?? '',
              whyItMatters: (item['whyItMatters'] as String?) ?? '',
              everydayExample: (item['everydayExample'] as String?) ?? '',
              reflectionPrompt: (item['reflectionPrompt'] as String?) ?? '',
              exploreMore: rawLinks,
              readTimeMinutes: (item['readTimeMinutes'] as num?)?.toInt() ?? 3,
            );

            if (lesson.hook.isNotEmpty && lesson.idea.isNotEmpty) {
              lessons.add(lesson);
              _fallbackLessonMeta[lessonId] = HybridAIResult(
                text: lesson.hook,
                source: InferenceSource.inCloud,
                engine: 'Gemini Cloud ($defaultCloudModel • PREFER_IN_CLOUD)',
                latencyMs: stopwatch.elapsedMilliseconds,
              );
            }
          }

          if (lessons.isNotEmpty) {
            return lessons;
          }
        }
      } catch (e) {
        stopwatch.stop();
        debugPrint('PREFER_IN_CLOUD daily pool failed ($e); falling back to on-device model.');
        if (currentMode == HybridInferenceMode.onlyInCloud) {
          throw HybridAIException('Cloud lesson generation failed: $e');
        }
      }
    }

    // 2. Offline / Cloud-Unavailable Fallback: On-Device Model (Apple Foundation Models / Gemini Nano)
    if (!kIsWeb) {
      final (domainName, theme) = selectedTopics.first;
      final lessonId = '${dateStr}_ondevice';
      final localPrompt = '''
Write a concise micro-learning lesson for Outside about "$theme" (Category: $domainName).
Use EXACTLY these uppercase labels on separate lines:
HOOK: <ONE short punchy sentence, max 20 words>
IDEA: <2 short paragraphs explaining the concept>
WHY_IT_MATTERS: <1 short paragraph on perspective>
EVERYDAY_EXAMPLE: <1 relatable modern scenario>
REFLECTION_PROMPT: <1 thoughtful journaling question>
''';

      try {
        final nativeResult = await _channel.invokeMapMethod<String, dynamic>(
          'generateHybridContent',
          {
            'prompt': localPrompt,
            'systemInstruction':
                'You are Outside, a witty cross-disciplinary educator. Strictly follow the labels and keep HOOK to 1 short sentence.',
            'mode': 'only_on_device',
            'cloudModel': defaultCloudModel,
          },
        );

        if (nativeResult != null) {
          final rawText = (nativeResult['text'] as String? ?? '').trim();
          final engine = (nativeResult['engine'] as String?) ?? 'On-Device Model';
          final latencyMs = (nativeResult['latencyMs'] as num?)?.toInt() ?? 0;

          final parsed = _parseLabeledLesson(
            rawText: rawText,
            lessonId: lessonId,
            dateStr: dateStr,
            fallbackCategory: domainName,
          );

          if (parsed != null) {
            _fallbackLessonMeta[lessonId] = HybridAIResult(
              text: parsed.hook,
              source: InferenceSource.onDevice,
              engine: engine,
              latencyMs: latencyMs,
              fallbackReason: currentMode == HybridInferenceMode.onlyOnDevice
                  ? 'On-Device Only mode selected'
                  : 'Cloud unreachable; generated offline on-device',
            );
            return [parsed];
          }
        }
      } on PlatformException catch (e) {
        throw HybridAIException(
          e.message ?? 'Both cloud and on-device lesson generation failed.',
        );
      } on MissingPluginException {
        throw const HybridAIException(
          'On-device AI channel unavailable and cloud could not be reached.',
        );
      }
    }

    throw const HybridAIException(
      'Unable to generate daily lesson pool (cloud and on-device unavailable).',
    );
  }

  Lesson? _parseLabeledLesson({
    required String rawText,
    required String lessonId,
    required String dateStr,
    required String fallbackCategory,
  }) {
    String extract(String label, List<String> nextLabels) {
      final nextPattern = nextLabels.map((l) => '$l:').join('|');
      final regex = RegExp(
        '$label:\\s*([\\s\\S]*?)(?=\\n(?:$nextPattern)|\$)',
        caseSensitive: false,
      );
      final match = regex.firstMatch(rawText);
      return match?.group(1)?.trim() ?? '';
    }

    var hook = extract('HOOK', ['IDEA', 'WHY_IT_MATTERS', 'EVERYDAY_EXAMPLE', 'REFLECTION_PROMPT']);
    var idea = extract('IDEA', ['WHY_IT_MATTERS', 'EVERYDAY_EXAMPLE', 'REFLECTION_PROMPT']);
    final why = extract('WHY_IT_MATTERS', ['EVERYDAY_EXAMPLE', 'REFLECTION_PROMPT']);
    final example = extract('EVERYDAY_EXAMPLE', ['REFLECTION_PROMPT']);
    final prompt = extract('REFLECTION_PROMPT', []);

    if (hook.isEmpty && idea.isEmpty) return null;

    // Safeguard: keep on-device HOOK punchy (max 2 sentences) so headline never overflows
    final sentences = hook.split(RegExp(r'(?<=[.!?])\s+'));
    if (sentences.length > 2) {
      final extra = sentences.sublist(2).join(' ');
      hook = sentences.take(2).join(' ').trim();
      idea = idea.isEmpty ? extra : '$extra\n\n$idea';
    }
    if (idea.isEmpty) return null;

    return Lesson(
      id: lessonId,
      publishDate: dateStr,
      category: fallbackCategory,
      hook: hook,
      idea: idea,
      whyItMatters: why.isNotEmpty
          ? why
          : 'Looking at familiar habits through a new mental model reveals blind spots hiding in plain sight.',
      everydayExample: example.isNotEmpty
          ? example
          : 'Notice the next time you default to an automatic choice today and pause to question the underlying frame.',
      reflectionPrompt: prompt.isNotEmpty
          ? prompt
          : 'Where in your routine could applying this perspective change your next decision?',
      readTimeMinutes: 3,
    );
  }

  String _modeToWireString(HybridInferenceMode mode) {
    switch (mode) {
      case HybridInferenceMode.preferOnDevice:
        return 'prefer_on_device';
      case HybridInferenceMode.onlyOnDevice:
        return 'only_on_device';
      case HybridInferenceMode.onlyInCloud:
        return 'only_in_cloud';
    }
  }
}
