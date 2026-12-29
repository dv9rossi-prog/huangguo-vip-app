import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

void main() {
  runApp(const HuangguoVIPApp());
}

const List<String> kApiBases = [
  'https://huangguoai.com',
  'https://ctb09.ir95e08v.cc',
];

const String kUserAgent =
    'Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15';

Map<String, String> buildMediaHeaders(String baseUrl) {
  return {
    'User-Agent': kUserAgent,
    'Referer': '$baseUrl/',
  };
}

String normalizeMediaUrl(String? rawUrl, String baseUrl) {
  if (rawUrl == null) return '';
  final url = rawUrl.trim();
  if (url.isEmpty) return '';
  if (url.startsWith('http://') || url.startsWith('https://')) {
    return url;
  }
  if (url.startsWith('//')) {
    return 'https:$url';
  }
  if (url.startsWith('/')) {
    return '$baseUrl$url';
  }
  return '$baseUrl/$url';
}

Future<String> probeHttpStatus(String url, Map<String, String> headers) async {
  final client = http.Client();
  try {
    final req = http.Request('GET', Uri.parse(url));
    req.headers.addAll(headers);
    req.headers['Range'] = 'bytes=0-1023';
    final res = await client.send(req).timeout(const Duration(seconds: 6));
    final contentType = res.headers['content-type'] ?? '未知类型';
    return 'HTTP ${res.statusCode} ($contentType)';
  } catch (e) {
    return '请求异常: $e';
  } finally {
    client.close();
  }
}

class HuangguoVIPApp extends StatelessWidget {
  const HuangguoVIPApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '黄果短剧 VIP版',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<Map<String, dynamic>> _dramas = [];
  bool _loading = true;
  String? _errorMsg;
  int _currentPage = 1;
  final int _totalPages = 144;
  String _filterStatus = 'all';
  String _filterSort = 'hot';
  bool _isVIP = true;
  String _activeApiBase = kApiBases.first;

  @override
  void initState() {
    super.initState();
    _loadVIPStatus();
    _loadDramas();
  }

  Future<void> _loadVIPStatus() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _isVIP = prefs.getBool('isVIP') ?? true;
    });
  }

  Future<void> _loadDramas() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });

    final errors = <String>[];
    for (final apiBase in kApiBases) {
      try {
        final params = <String, String>{
          'page': _currentPage.toString(),
          if (_filterSort == 'hot') 'sort': 'hot',
          if (_filterSort == 'new') 'sort': 'new',
          if (_filterStatus == 'completed') 'is_finished': '1',
          if (_filterStatus == 'unfinished') 'is_finished': '0',
        };
        final uri =
            Uri.parse('$apiBase/api/videos').replace(queryParameters: params);
        final response = await http.get(
          uri,
          headers: {
            'Accept': 'application/json',
            'User-Agent': kUserAgent,
            'Referer': '$apiBase/',
          },
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          if (data['status'] == 1 && data['data'] != null) {
            final items = data['data']['items'] as List<dynamic>?;
            if (items != null) {
              if (!mounted) return;
              setState(() {
                _activeApiBase = apiBase;
                _dramas.clear();
                for (final item in items) {
                  final rawCover = item['cover']?.toString() ?? '';
                  _dramas.add({
                    'id': int.tryParse('${item['id']}') ?? 0,
                    'title': item['title'] ?? '',
                    'cover': normalizeMediaUrl(rawCover, apiBase),
                    'score': double.tryParse('${item['score'] ?? 0}') ?? 0.0,
                    'episodes': item['episode_count'] ?? 1,
                    'isFinished':
                        item['is_finished'] == true || item['is_finished'] == 1,
                    'tags': item['tags'] ?? [],
                    'desc': item['description'] ?? '',
                  });
                }
                _loading = false;
              });
              return;
            }
          }
          errors.add('$apiBase -> 返回格式异常 (${response.statusCode})');
        } else {
          errors.add('$apiBase -> HTTP ${response.statusCode}');
        }
      } catch (e) {
        debugPrint('API error ($apiBase): $e');
        errors.add('$apiBase -> $e');
      }
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _errorMsg = errors.join('\n');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('黄果短剧'),
            if (_isVIP)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.amber,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'VIP',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDramas,
          ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilterDialog,
          ),
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => HistoryPage(apiBase: _activeApiBase),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _dramas.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '加载失败：\n${_errorMsg ?? "暂无数据"}',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadDramas,
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Container(
                      width: double.infinity,
                      color: Colors.black45,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Text(
                        '当前接口: $_activeApiBase',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                    Expanded(
                      child: GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          childAspectRatio: 3 / 4,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        padding: const EdgeInsets.all(8),
                        itemCount: _dramas.length +
                            (_currentPage < _totalPages ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _dramas.length) {
                            return Center(
                              child: ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _currentPage++;
                                  });
                                  _loadDramas();
                                },
                                child: const Text('加载更多'),
                              ),
                            );
                          }
                          final drama = _dramas[index];
                          return DramaCard(
                            drama: drama,
                            headers: buildMediaHeaders(_activeApiBase),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => DetailPage(
                                  dramaId: drama['id'] as int,
                                  preferredBase: _activeApiBase,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }

  void _showFilterDialog() {
    String tempStatus = _filterStatus;
    String tempSort = _filterSort;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('筛选条件'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('状态'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilterChip(
                    label: const Text('全部'),
                    selected: tempStatus == 'all',
                    onSelected: (_) {
                      setDialogState(() => tempStatus = 'all');
                    },
                  ),
                  FilterChip(
                    label: const Text('已完结'),
                    selected: tempStatus == 'completed',
                    onSelected: (_) {
                      setDialogState(() => tempStatus = 'completed');
                    },
                  ),
                  FilterChip(
                    label: const Text('连载中'),
                    selected: tempStatus == 'unfinished',
                    onSelected: (_) {
                      setDialogState(() => tempStatus = 'unfinished');
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text('排序'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilterChip(
                    label: const Text('热门'),
                    selected: tempSort == 'hot',
                    onSelected: (_) {
                      setDialogState(() => tempSort = 'hot');
                    },
                  ),
                  FilterChip(
                    label: const Text('最新'),
                    selected: tempSort == 'new',
                    onSelected: (_) {
                      setDialogState(() => tempSort = 'new');
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _filterStatus = tempStatus;
                  _filterSort = tempSort;
                  _currentPage = 1;
                });
                _loadDramas();
                Navigator.pop(context);
              },
              child: const Text('应用'),
            ),
          ],
        ),
      ),
    );
  }
}

class DramaCard extends StatelessWidget {
  final Map<String, dynamic> drama;
  final Map<String, String> headers;
  final VoidCallback onTap;

  const DramaCard({
    super.key,
    required this.drama,
    required this.headers,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final coverUrl = drama['cover']?.toString() ?? '';

    return GestureDetector(
      onTap: onTap,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: coverUrl.isEmpty
                  ? Container(
                      color: Colors.grey[800],
                      child: const Center(
                        child: Text('无封面地址', style: TextStyle(fontSize: 11)),
                      ),
                    )
                  : Image.network(
                      coverUrl,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      headers: headers,
                      errorBuilder: (context, error, stackTrace) {
                        final errText = error.toString();
                        final codeMatch =
                            RegExp(r'statusCode:\s*(\d+)').firstMatch(errText);
                        final shortMsg = codeMatch != null
                            ? '图裂 HTTP ${codeMatch.group(1)}'
                            : '图片加载失败';
                        return Container(
                          color: Colors.grey[850],
                          padding: const EdgeInsets.all(6),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.broken_image,
                                  color: Colors.orangeAccent,
                                  size: 24,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  shortMsg,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Colors.orangeAccent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    drama['title'].toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          (drama['score'] as double).toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          drama['isFinished'] == true
                              ? '全${drama['episodes']}集'
                              : '更新至${drama['episodes']}集',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DetailPage extends StatefulWidget {
  final int dramaId;
  final String preferredBase;

  const DetailPage({
    super.key,
    required this.dramaId,
    required this.preferredBase,
  });

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  Map<String, dynamic>? _drama;
  List<String> _episodeKeys = [];
  bool _loading = true;
  String? _errorMsg;
  late String _usedBase;

  @override
  void initState() {
    super.initState();
    _usedBase = widget.preferredBase;
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });

    final basesToTry = <String>[
      widget.preferredBase,
      ...kApiBases.where((b) => b != widget.preferredBase),
    ];

    final errors = <String>[];

    for (final apiBase in basesToTry) {
      try {
        final response = await http.get(
          Uri.parse('$apiBase/video/${widget.dramaId}/'),
          headers: {
            'User-Agent': kUserAgent,
            'Referer': '$apiBase/',
          },
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final html = response.body;
          final match = RegExp(
            r'<script[^>]*id="videoInitialData"[^>]*>(.*?)</script>',
            dotAll: true,
          ).firstMatch(html);

          if (match != null) {
            final jsonStr = match.group(1)!;
            final data = json.decode(jsonStr);
            final tracking = data['tracking'] as Map<String, dynamic>?;
            final totalEp = tracking?['total_episode'] ?? 1;
            final epPlaySrcs =
                (data['epPlaySrcs'] as Map<String, dynamic>?) ?? {};
            final availableEps = epPlaySrcs.keys.length;
            final totalEpNum = int.tryParse('$totalEp') ?? 1;
            final isFinished =
                availableEps >= totalEpNum || data['is_finished'] == true;

            final keys = epPlaySrcs.keys.map((e) => e.toString()).toList()
              ..sort((a, b) {
                final na = int.tryParse(a);
                final nb = int.tryParse(b);
                if (na != null && nb != null) return na.compareTo(nb);
                return a.compareTo(b);
              });

            final rawCover = data['posterSrc']?.toString() ?? '';

            if (!mounted) return;
            setState(() {
              _usedBase = apiBase;
              _drama = {
                'id': widget.dramaId,
                'title': data['title'] ?? '',
                'cover': normalizeMediaUrl(rawCover, apiBase),
                'desc': data['description'] ?? '',
                'tags': data['tags'] ?? [],
                'totalEpisodes': totalEp,
                'availableEpisodes': availableEps,
                'isFinished': isFinished,
                'epPlaySrcs': epPlaySrcs,
                'score': data['score'] ?? 0,
              };
              _episodeKeys = keys;
              _loading = false;
            });
            return;
          } else {
            errors.add('$apiBase -> 页面未包含 videoInitialData');
          }
        } else {
          errors.add('$apiBase -> HTTP ${response.statusCode}');
        }
      } catch (e) {
        debugPrint('Detail error ($apiBase): $e');
        errors.add('$apiBase -> $e');
      }
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _errorMsg = errors.join('\n');
    });
  }

  @override
  Widget build(BuildContext context) {
    final coverUrl = _drama?['cover']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(_drama?['title']?.toString() ?? '加载中...'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _drama == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '详情加载失败：\n${_errorMsg ?? "未知错误"}',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadDetail,
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (coverUrl.isNotEmpty)
                        Image.network(
                          coverUrl,
                          width: double.infinity,
                          height: 240,
                          fit: BoxFit.cover,
                          headers: buildMediaHeaders(_usedBase),
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              width: double.infinity,
                              height: 240,
                              color: Colors.grey[850],
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                child: Text(
                                  '封面加载失败：\n$error\n\n地址：$coverUrl',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.orangeAccent,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _drama!['title'].toString(),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  _drama!['isFinished'] == true ? '已完结' : '连载中',
                                  style: const TextStyle(color: Colors.amber),
                                ),
                                const SizedBox(width: 16),
                                Text(
                                  _drama!['isFinished'] == true
                                      ? '全${_drama!['totalEpisodes']}集'
                                      : '更新至${_drama!['availableEpisodes']}集',
                                ),
                                const SizedBox(width: 16),
                                Text('${_drama!['score']}分'),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: (_drama!['tags'] as List<dynamic>)
                                  .map(
                                    (tag) => Chip(
                                      label: Text(tag.toString()),
                                      backgroundColor:
                                          Colors.amber.withAlpha(51),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 16),
                            Text(_drama!['desc'].toString()),
                            const SizedBox(height: 24),
                            const Text(
                              '剧集列表',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (_episodeKeys.isEmpty)
                              const Text('暂无可播放剧集')
                            else
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _episodeKeys.map((epKey) {
                                  final label = int.tryParse(epKey) != null
                                      ? '第$epKey集'
                                      : epKey;
                                  return ElevatedButton(
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => PlayerPage(
                                          dramaId: widget.dramaId,
                                          episodeKey: epKey,
                                          epPlaySrcs: _drama!['epPlaySrcs']
                                              as Map<String, dynamic>,
                                          dramaTitle:
                                              _drama!['title'].toString(),
                                          apiBase: _usedBase,
                                        ),
                                      ),
                                    ),
                                    child: Text(label),
                                  );
                                }).toList(),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}

class PlayerPage extends StatefulWidget {
  final int dramaId;
  final String episodeKey;
  final Map<String, dynamic> epPlaySrcs;
  final String dramaTitle;
  final String apiBase;

  const PlayerPage({
    super.key,
    required this.dramaId,
    required this.episodeKey,
    required this.epPlaySrcs,
    required this.dramaTitle,
    required this.apiBase,
  });

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _errorMsg;
  String _resolvedUrl = '';
  String _probeResult = '未检测';
  String _rawSourcePreview = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _initPlayer();
    _startProgressTimer();
  }

  String _extractVideoUrl(dynamic raw) {
    String? candidate;
    if (raw is String) {
      candidate = raw;
    } else if (raw is Map) {
      candidate = (raw['url'] ?? raw['src'] ?? raw['play_url'])?.toString();
    } else if (raw != null) {
      candidate = raw.toString();
    }
    return normalizeMediaUrl(candidate, widget.apiBase);
  }

  void _onControllerUpdate() {
    final c = _controller;
    if (c == null || !mounted) return;
    if (c.value.hasError) {
      final desc = c.value.errorDescription ?? '播放器未知错误';
      if (_errorMsg != desc) {
        setState(() {
          _loading = false;
          _errorMsg = '播放器报错：$desc';
        });
      }
    }
  }

  Future<void> _initPlayer() async {
    final rawSource = widget.epPlaySrcs[widget.episodeKey];
    final videoUrl = _extractVideoUrl(rawSource);

    setState(() {
      _loading = true;
      _errorMsg = null;
      _resolvedUrl = videoUrl;
      _rawSourcePreview = rawSource?.toString() ?? 'null';
      _probeResult = '检测中...';
    });

    if (videoUrl.isEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMsg = '该集没有可用的播放地址';
        _probeResult = '无地址';
      });
      return;
    }

    final headers = buildMediaHeaders(widget.apiBase);
    final probe = await probeHttpStatus(videoUrl, headers);
    if (!mounted) return;
    setState(() {
      _probeResult = probe;
    });

    try {
      final oldController = _controller;
      if (oldController != null) {
        oldController.removeListener(_onControllerUpdate);
        await oldController.dispose();
      }

      final controller = VideoPlayerController.networkUrl(
        Uri.parse(videoUrl),
        httpHeaders: headers,
      );
      controller.addListener(_onControllerUpdate);
      _controller = controller;

      await controller.initialize().timeout(const Duration(seconds: 15));

      if (controller.value.hasError) {
        throw Exception(controller.value.errorDescription ?? '初始化后播放器异常');
      }

      final prefs = await SharedPreferences.getInstance();
      final savedTime =
          prefs.getDouble('progress_${widget.dramaId}_${widget.episodeKey}');
      if (savedTime != null && savedTime > 0) {
        await controller.seekTo(Duration(seconds: savedTime.toInt()));
      }

      await controller.play();

      if (!mounted) return;
      setState(() => _loading = false);
    } catch (e) {
      debugPrint('Player error: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMsg = '播放失败：$e';
      });
    }
  }

  void _startProgressTimer() {
    _timer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (_controller != null && _controller!.value.isInitialized) {
        _saveProgress();
      }
    });
  }

  Future<void> _saveProgress() async {
    if (_controller == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
      'progress_${widget.dramaId}_${widget.episodeKey}',
      _controller!.value.position.inSeconds.toDouble(),
    );
    await prefs.setInt('last_drama_id', widget.dramaId);
    await prefs.setString('last_episode_key', widget.episodeKey);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller?.removeListener(_onControllerUpdate);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final epLabel = int.tryParse(widget.episodeKey) != null
        ? '第${widget.episodeKey}集'
        : widget.episodeKey;

    final isReady = _controller != null &&
        _controller!.value.isInitialized &&
        !_controller!.value.hasError &&
        _errorMsg == null;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.dramaTitle} - $epLabel'),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loading)
              const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (isReady)
              Column(
                children: [
                  AspectRatio(
                    aspectRatio: _controller!.value.aspectRatio > 0
                        ? _controller!.value.aspectRatio
                        : 16 / 9,
                    child: VideoPlayer(_controller!),
                  ),
                  VideoProgressIndicator(
                    _controller!,
                    allowScrubbing: true,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.replay_10),
                        onPressed: () => _controller!.seekTo(
                          _controller!.value.position -
                              const Duration(seconds: 10),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _controller!.value.isPlaying
                              ? Icons.pause
                              : Icons.play_arrow,
                        ),
                        onPressed: () {
                          setState(() {
                            _controller!.value.isPlaying
                                ? _controller!.pause()
                                : _controller!.play();
                          });
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.forward_10),
                        onPressed: () => _controller!.seekTo(
                          _controller!.value.position +
                              const Duration(seconds: 10),
                        ),
                      ),
                    ],
                  ),
                ],
              )
            else
              Container(
                color: Colors.grey[900],
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: Colors.orangeAccent,
                      size: 40,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMsg ?? '视频未就绪',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _initPlayer,
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white24),
              ),
              child: SelectableText(
                '【手机诊断信息】\n'
                '接口域名：${widget.apiBase}\n'
                '链接检测：$_probeResult\n'
                '解析地址：$_resolvedUrl\n'
                '原始数据：$_rawSourcePreview',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HistoryPage extends StatefulWidget {
  final String apiBase;

  const HistoryPage({super.key, required this.apiBase});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final lastDramaId = prefs.getInt('last_drama_id');
    final lastEpisodeKey = prefs.getString('last_episode_key');
    final legacyEpisode = prefs.getInt('last_episode');
    final ep = lastEpisodeKey ?? legacyEpisode?.toString();

    if (lastDramaId != null && ep != null) {
      if (!mounted) return;
      setState(() {
        _history = [
          {
            'dramaId': lastDramaId,
            'episode': ep,
          }
        ];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('观看历史'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove('last_drama_id');
              await prefs.remove('last_episode_key');
              await prefs.remove('last_episode');
              if (!mounted) return;
              setState(() => _history.clear());
            },
          ),
        ],
      ),
      body: _history.isEmpty
          ? const Center(child: Text('暂无观看历史'))
          : ListView.builder(
              itemCount: _history.length,
              itemBuilder: (context, index) {
                final item = _history[index];
                return ListTile(
                  title: Text('短剧 ID: ${item['dramaId']}'),
                  subtitle: Text('第${item['episode']}集'),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => DetailPage(
                        dramaId: item['dramaId'] as int,
                        preferredBase: widget.apiBase,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
