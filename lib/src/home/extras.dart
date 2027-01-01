part of '../home_screen.dart';

String _isoDay(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The home page's additions (owner 2026-12-26): today (calendar), my tasks,
/// month income, shops health, emergency stop and search.
extension _HomeExtras on _HomeScreenState {
  /// Today's hub changes, this month's payments and my tasks. Never blocks.
  Future<void> _readExtras() async {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    _tasks = await HubTask.load();
    final hub = widget.hub;
    if (hub == null) {
      _today = previewAudit.take(4).toList();
      _payments = previewBilling.$2;
      _rates = const {'SAR': 0.2667};
      _backups = {
        for (final s in widget.preview)
          s.id: midnight.subtract(const Duration(hours: 3)),
      };
      // Preview: one server near sleep, one asleep.
      _pings = {
        for (final (i, s) in widget.preview.indexed)
          s.id: {
            'status': i == 2
                ? 540
                : i == 1
                ? null
                : 200,
            'last_ok': now
                .subtract(
                  Duration(
                    days: i == 1
                        ? 4
                        : i == 2
                        ? 9
                        : 0,
                  ),
                )
                .toIso8601String(),
          },
      };
      _expenses = [
        {'amount': 20, 'currency': 'USD', 'spent_on': _isoDay(now)},
      ];
    } else {
      try {
        final rows = await hub
            .from('shop_backups')
            .select('shop_id, taken_at')
            .order('taken_at', ascending: false)
            .limit(200);
        final last = <String, DateTime>{};
        for (final r in rows) {
          final t = DateTime.tryParse('${r['taken_at']}');
          if (t != null) last.putIfAbsent('${r['shop_id']}', () => t);
        }
        _backups = last;
      } catch (_) {}
      try {
        _today = List<Map<String, dynamic>>.from(
          await hub
              .from('audit_log')
              .select()
              .gte('at', midnight.toUtc().toIso8601String())
              .order('at', ascending: false),
        );
      } catch (_) {
        _today = null;
      }
      try {
        _payments = List<Map<String, dynamic>>.from(
          await hub
              .from('payments')
              .select()
              .gte('paid_on', _isoDay(DateTime(now.year, now.month))),
        );
        _rates = {
          for (final r in await hub.from('fx_rates').select())
            '${r['currency']}': double.tryParse('${r['usd_per_unit']}') ?? 0,
        };
      } catch (_) {
        _payments = null;
      }
    }
    if (hub != null) {
      Future<List<Map<String, dynamic>>> read(String table) async {
        try {
          return List<Map<String, dynamic>>.from(
            await hub.from(table).select(),
          );
        } catch (_) {
          return const [];
        }
      }

      await _readPings();
      await AlertStore(hub).load();
      _leads = await read('leads');
      _expenses = await read('expenses');
      _reminders = await read('reminders');
    }
    _redraw();
  }

  String _shopName(List<HubShop> shops, Object? id) =>
      shops.where((s) => s.id == id).firstOrNull?.name ?? '';

  /// Payments due and contracts ending in the next 30 days (late included).
  List<(DateTime, String)> _upcoming(List<HubShop> shops) {
    final o = _overview;
    if (o == null) return const [];
    final now = DateTime.now();
    final end = now.add(const Duration(days: 30));
    final out = <(DateTime, String)>[];
    for (final b in o.bills) {
      final d = DateTime.tryParse('${b['next_due'] ?? ''}');
      if (d != null && d.isBefore(end)) {
        out.add((d, 'دفعة · ${_shopName(shops, b['shop_id'])}'));
      }
    }
    for (final c in o.contracts) {
      final d = DateTime.tryParse('${c['ends_on'] ?? ''}');
      if (d != null && d.isBefore(end)) {
        out.add((d, 'نهاية عقد · ${_shopName(shops, c['shop_id'])}'));
      }
    }
    for (final (rows, field, label, title) in [
      (_leads, 'follow_on', 'متابعة', 'name'),
      (_reminders, 'due_on', 'تجديد', 'title'),
    ]) {
      for (final r in rows) {
        final d = DateTime.tryParse('${r[field] ?? ''}');
        if (r['done'] != true && d != null && d.isBefore(end)) {
          out.add((d, '$label · ${r[title]}'));
        }
      }
    }
    return out..sort((a, b) => a.$1.compareTo(b.$1));
  }

  Future<void> _calendar(List<HubShop> shops) async {
    final now = DateTime.now();
    final today = _isoDay(now);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HubColors.bg,
      builder: (c) => SafeArea(
        child: StatefulBuilder(
          builder: (c, set) {
            final tasks = [
              for (final t in _tasks)
                if (!t.done || t.day == today) t,
            ]..sort((a, b) => a.day.compareTo(b.day));
            final upcoming = _upcoming(shops);
            void toggle(HubTask t) {
              set(() => t.done = !t.done);
              HubTask.save(_tasks);
            }

            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(c).size.height * .85,
              ),
              child: ListView(
                key: ValueKey('calendarSheet'),
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(16, 16, 16, 20),
                children: [
                  PageHead(
                    dayAr(now),
                    end: OutlinePill(
                      'مهمة جديدة',
                      key: ValueKey('addTask'),
                      small: true,
                      onPressed: () async {
                        if (await _addTask(shops)) set(() {});
                      },
                    ),
                  ),
                  if (tasks.isNotEmpty)
                    Sec(
                      title: 'مهامي',
                      children: [
                        for (final t in tasks)
                          DRow(
                            title: t.text,
                            titleStyle: t.done
                                ? mutedStyle.copyWith(
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                            sub: [
                              dmy(t.day),
                              if (t.shopId != null) _shopName(shops, t.shopId),
                            ].join(' · '),
                            subColor: !t.done && t.day.compareTo(today) < 0
                                ? HubColors.danger
                                : null,
                            end: [
                              ActText(
                                t.done ? 'إرجاع' : 'تم',
                                onTap: () => toggle(t),
                              ),
                            ],
                          ),
                      ],
                    ),
                  Sec(
                    title: 'تعديلات اليوم',
                    children: [
                      if (_today == null)
                        DRow(title: 'تعذّرت القراءة', titleStyle: mutedStyle)
                      else if (_today!.isEmpty)
                        DRow(title: 'لا توجد تعديلات', titleStyle: mutedStyle),
                      for (final a in _today ?? const [])
                        DRow(
                          title: [
                            _actionAr(a['action']),
                            _shopName(shops, a['shop_id']),
                          ].where((x) => x.isNotEmpty).join(' · '),
                          end: [EndNote(_when(a['at']))],
                        ),
                    ],
                  ),
                  Sec(
                    title: 'المواعيد القادمة',
                    children: [
                      if (upcoming.isEmpty)
                        DRow(title: 'لا توجد مواعيد', titleStyle: mutedStyle),
                      for (final (d, label) in upcoming)
                        DRow(
                          title: label,
                          end: [EndNote(dmy(d.toIso8601String()))],
                        ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    _redraw();
  }

  Future<bool> _addTask(List<HubShop> shops) async {
    final v = await askForm(
      context,
      'مهمة جديدة',
      ['المهمة', 'التاريخ (سنة-شهر-يوم)', 'اسم المحل (اختياري)'],
      initial: ['', _isoDay(DateTime.now()), ''],
    );
    if (v == null || v[0].trim().isEmpty) return false;
    final d = DateTime.tryParse(v[1].trim());
    final name = v[2].trim();
    _tasks.add(
      HubTask(
        v[0].trim(),
        _isoDay(d ?? DateTime.now()),
        shopId: name.isEmpty
            ? null
            : shops.where((s) => s.name.contains(name)).firstOrNull?.id,
      ),
    );
    await HubTask.save(_tasks);
    return true;
  }

  /// Month income: received (payments) and what is still due (billing).
  /// Shown to the owner only, never to a support login.
  Widget _income() {
    final pays = _payments;
    final o = _overview;
    if (pays == null || o == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final end = DateTime(now.year, now.month + 1);
    final (got, m1) = totalUsd(pays, _rates);
    final (left, m2) = totalUsd([
      for (final b in o.bills)
        if (DateTime.tryParse('${b['next_due'] ?? ''}')?.isBefore(end) ?? false)
          b,
    ], _rates);
    final (spent, m3) = totalUsd([
      for (final e in _expenses)
        if (DateTime.tryParse('${e['spent_on']}') case final d?
            when d.year == now.year && d.month == now.month)
          e,
    ], _rates);
    final missing = {...m1, ...m2, ...m3};
    final goal = HubPrefs.monthGoal;
    final rate = HubPrefs.currency == 'USD' ? 1.0 : _rates[HubPrefs.currency];
    final shown = rate == null || rate == 0 ? got : got / rate;
    final done = goal > 0 ? (shown / goal).clamp(0.0, 1.0) : 0.0;
    return Sec(
      key: ValueKey('income'),
      title: 'دخل الشهر',
      children: [
        DRow(title: 'المقبوض', end: [EndNote(inDisplayCurrency(got, _rates))]),
        DRow(
          title: 'الباقي',
          sub: missing.isEmpty ? null : 'بلا سعر صرف: ${missing.join('، ')}',
          end: [EndNote(inDisplayCurrency(left, _rates))],
        ),
        DRow(
          key: ValueKey('expensesRow'),
          title: 'المصاريف',
          onTap: () => _records(expensesKind),
          end: [EndNote(inDisplayCurrency(spent, _rates))],
        ),
        DRow(
          title: 'صافي الربح',
          end: [EndNote(inDisplayCurrency(got - spent, _rates))],
        ),
        DRow(
          key: ValueKey('goal'),
          title: 'هدف الشهر',
          onTap: _setGoal,
          end: [
            if (goal > 0) ...[
              SizedBox(
                width: 110,
                child: LinearProgressIndicator(
                  value: done,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: HubColors.sage,
                  backgroundColor: HubColors.edge,
                ),
              ),
              SizedBox(width: 8),
              EndNote('${(done * 100).floor()}%'),
            ] else
              ActText('حدّد', onTap: _setGoal),
          ],
        ),
      ],
    );
  }

  /// One folded line of the home: open, [body] slides out from under its box,
  /// a lower and narrower layer (asked on 2027-01-01).
  /// [live] runs a thin light around it.
  Widget _fold(
    String id, {
    required Widget lead,
    required String title,
    String? sub,
    String note = '',
    Color? noteColor,
    Color? live,
    required List<Widget> body,
  }) {
    final open = HubPrefs.openFolds.contains(id);
    final head = InkWell(
      key: ValueKey('fold_$id'),
      borderRadius: BorderRadius.circular(14),
      onTap: () => _toggleFold(id),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        child: Row(
          children: [
            lead,
            SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (sub != null) Text(sub, style: mutedStyle, maxLines: 1),
                ],
              ),
            ),
            if (note.isNotEmpty) ...[
              SizedBox(width: 8),
              EndNote(note, color: noteColor),
            ],
            SizedBox(width: 8),
            AnimatedRotation(
              turns: open ? .5 : 0,
              duration: Duration(milliseconds: 150),
              child: Icon(Icons.expand_more, size: 18, color: HubColors.label),
            ),
          ],
        ),
      ),
    );
    Widget box = Container(
      clipBehavior: Clip.antiAlias,
      decoration: RaisedBox(),
      child: Material(type: MaterialType.transparency, child: head),
    );
    if (live != null) box = LiveBorder(color: live, child: box);
    return Padding(
      padding: EdgeInsets.only(bottom: 14),
      // Bottom up, so that the box is painted over what comes from under it.
      child: Column(
        verticalDirection: VerticalDirection.up,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UnderDrawer(
            key: ValueKey('drawer_$id'),
            open: open,
            child: FlatSec(
              title: title,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, part) in body.indexed)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: i == 0
                            ? null
                            : Border(top: BorderSide(color: HubColors.edge)),
                      ),
                      child: part,
                    ),
                ],
              ),
            ),
          ),
          Lifted(child: box),
        ],
      ),
    );
  }

  Widget _foldIcon(IconData icon) => Icon(icon, size: 18, color: HubColors.sand);

  /// All the servers in one line: whether anything needs a look.
  Widget _serversLine(List<HubShop> shops, List<Widget> body) {
    final now = DateTime.now();
    final o = _overview;
    var bad = 0, worst = false, unknown = 0;
    DateTime? last;
    for (final s in shops) {
      final ping = _pings[s.id];
      final state = serverState(ping, now);
      final offline = o?.snap(s)?.connected == false;
      if (offline || state == ServerState.asleep) {
        bad++;
        worst = true;
      } else if (state == ServerState.nearSleep) {
        bad++;
      } else if (state == ServerState.unknown) {
        unknown++;
      }
      final t = DateTime.tryParse('${ping?['last_ok'] ?? ''}')?.toLocal();
      if (t != null && (last == null || t.isAfter(last))) last = t;
    }
    final hubDown = o != null && _today == null;
    final title = o == null
        ? 'جارٍ فحص السيرفرات…'
        : hubDown
        ? 'سيرفر القاعدة غير متصل'
        : bad == 1
        ? 'سيرفر واحد يحتاج انتباهك'
        : bad > 1
        ? '$bad سيرفرات تحتاج انتباهك'
        : unknown > 0
        ? 'بعض السيرفرات لم يُقَس بعد'
        : 'السيرفرات كلها تعمل';
    final color = o == null
        ? HubColors.outline
        : hubDown || worst
        ? HubColors.danger
        : bad > 0 || unknown > 0
        ? HubColors.warn
        : HubColors.sage;
    return _fold(
      'servers',
      lead: Dot(color),
      title: title,
      live: o == null ? null : color,
      sub: [
        'القاعدة و${shopsCountAr(shops.length)}',
        if (last != null) 'آخر رد ${agoAr(last, now)}',
      ].join(' · '),
      body: body,
    );
  }

  Widget _moneyFold() {
    final (due, late) = _overview?.dueThisMonth(DateTime.now()) ?? (0, 0);
    return _fold(
      'money',
      lead: _foldIcon(Icons.payments_outlined),
      title: 'المال',
      note: _overview == null
          ? ''
          : due == 0
          ? 'لا مستحقات هذا الشهر'
          : late == 0
          ? 'مستحق $due'
          : 'مستحق $due · متأخر $late',
      noteColor: late > 0 ? HubColors.danger : null,
      body: [_income()],
    );
  }

  Widget _workFold() {
    final open = _leads.where((l) => l['done'] != true).length;
    final trial = _leads.any(waitingTrial);
    return _fold(
      'work',
      lead: _foldIcon(Icons.event_note_outlined),
      title: 'أعمالي',
      note: trial
          ? 'طلب تجربة جديد'
          : open > 0
          ? 'مفتوح $open'
          : '',
      noteColor: trial ? HubColors.warn : null,
      body: [_work()],
    );
  }

  Widget _shopsFold(List<HubShop> shops) {
    final o = _overview;
    return _fold(
      'shops',
      lead: _foldIcon(Icons.storefront_outlined),
      title: 'المحلات',
      note: o == null ? '' : 'متصل ${o.connected.length} من ${shops.length}',
      body: [_shopsSec(shops)],
    );
  }

  Widget _recentFold(List<HubShop> shops) => _fold(
    'recent',
    lead: _foldIcon(Icons.history),
    title: 'آخر الحركات',
    note: _audit.isEmpty ? '' : _actionAr(_audit.first['action']),
    body: [_recent(shops)],
  );

  /// Every server: the last automatic call, when the week counted from the
  /// last answer ends, and the days left. An estimate: Supabase does not
  /// publish its own counter.
  Widget _servers(List<HubShop> shops) {
    final now = DateTime.now();
    DRow row(String key, String title, Map<String, dynamic>? ping) {
      final state = serverState(ping, now);
      final last = DateTime.tryParse('${ping?['last_ok'] ?? ''}')?.toLocal();
      final ends = last?.add(const Duration(days: 7));
      final left = ends == null
          ? 0
          : (ends.difference(now).inMinutes / (24 * 60)).ceil();
      return DRow(
        key: ValueKey('server_$key'),
        dot: switch (state) {
          ServerState.ok => HubColors.sage,
          ServerState.nearSleep => HubColors.warn,
          ServerState.asleep => HubColors.danger,
          ServerState.unknown => HubColors.outline,
        },
        title: title,
        sub: [
          if (last == null)
            'لم يبدأ القياس بعد'
          else ...[
            'آخر رد: ${seenAt(last.toIso8601String(), now)} (${agoAr(last, now)})',
            if (state != ServerState.asleep)
              'ينطفئ بلا نشاط: ${fmtDate(ends!.toIso8601String())}',
          ],
          if (ping != null && key != 'hub')
            switch (ping['status']) {
              540 => 'النداء الآلي: السيرفر خامل',
              final int c when c >= 200 && c < 300 => 'النداء الآلي: ناجح',
              null => 'النداء الآلي: بلا رد',
              final c => 'النداء الآلي: فشل ($c)',
            },
        ].join('\n'),
        end: [
          EndNote(
            state == ServerState.asleep
                ? 'خامل'
                : last == null
                ? '—'
                : left <= 0
                ? 'انتهت المهلة'
                : 'باقي $left أيام',
          ),
        ],
      );
    }

    return Sec(
      key: const ValueKey('servers'),
      title: 'السيرفرات (تقدير)',
      children: [
        Padding(
          key: const ValueKey('serversNote'),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Text(
            'تُنبَّه السيرفرات تلقائياً كل ساعة لتبقى مستيقظة، حتى والتطبيق مغلق؛ لا يلزم أن تفتحه.',
            style: mutedStyle.copyWith(height: 1.5),
          ),
        ),
        // The hub itself has just answered this page.
        row('hub', 'سيرفر القاعدة', {
          'status': 200,
          'last_ok': now.toIso8601String(),
        }),
        ..._homeRows(
          'servers',
          shops,
          (s) => row(s.id, s.name, _pings[s.id]),
          keep: (s) => const {
            ServerState.nearSleep,
            ServerState.asleep,
          }.contains(serverState(_pings[s.id], now)),
        ),
      ],
    );
  }

  /// «شبكة النداء»: whom each server calls and the answer (developer only;
  /// read when the section opens).
  Widget _mesh(List<HubShop> shops) {
    final hub = widget.hub;
    if (hub != null && !HubPrefs.admin) return const SizedBox.shrink();
    final names = {for (final s in shops) s.id: s.name};
    final sample = hub == null ? previewMesh(DateTime.now()) : null;
    Future<List<MeshPeer>?> Function() read(
      String id,
      Future<Object?> Function() call,
    ) =>
        () async => parseMesh(sample != null ? sample[id] : await call());
    return MeshSection(
      key: const ValueKey('meshSection'),
      shopNames: names,
      sources: [
        MeshSource(
          'hub',
          meshPeerName('hub'),
          read('hub', () => hub!.rpc('mesh_status')),
        ),
        for (final id in meshShopIds)
          if (shops.where((s) => s.id == id).firstOrNull case final s?)
            MeshSource(
              id,
              s.name,
              read(id, () => ShopLink(s, hub!).meshStatus()),
            )
          else if (hub == null)
            MeshSource(id, meshPeerName(id), read(id, () async => null)),
      ],
    );
  }

  /// One light per shop, with the first reason.
  Widget _health(List<HubShop> shops) {
    final o = _overview;
    if (o == null || shops.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return Sec(
      key: ValueKey('health'),
      title: 'صحة المحلات',
      children: [
        ..._homeRows('health', shops, (s) {
            final snap = o.snap(s);
            final score = snap == null ? null : healthScore(snap, now);
            final alerts = snap == null
                ? const <HubAlert>[]
                : alertsFor(snap, now);
            final backup = _backups[s.id];
            final old =
                backup == null ||
                now.difference(backup) > const Duration(days: 2);
            final server = serverState(_pings[s.id], now);
            final row = DRow(
              key: ValueKey('health_${s.id}'),
              dot: score == null
                  ? HubColors.outline
                  : score >= 85
                  ? HubColors.sage
                  : score >= 50
                  ? HubColors.warn
                  : HubColors.danger,
              title: s.name,
              sub: [
                if (server == ServerState.asleep) 'السيرفر خامل',
                if (server == ServerState.nearSleep) 'السيرفر قريب من الخمول',
                if (alerts.isNotEmpty) alerts.first.title,
                backup == null
                    ? 'بلا نسخة احتياطية'
                    : 'آخر نسخة ${seenAt(backup.toIso8601String(), now)}',
              ].join(' · '),
              subColor: old ? HubColors.warn : null,
              onTap: () => _openShop(s),
              end: [
                if (server == ServerState.asleep ||
                    server == ServerState.nearSleep)
                  ActText(
                    'نشّط',
                    key: ValueKey('wake_${s.id}'),
                    onTap: () => _wake(s),
                  )
                else
                  EndNote(healthWord(score)),
              ],
            );
            return switch (server) {
              ServerState.asleep => ColoredBox(
                color: HubColors.danger.withValues(alpha: .14),
                child: row,
              ),
              ServerState.nearSleep => ColoredBox(
                color: HubColors.warn.withValues(alpha: .14),
                child: row,
              ),
              _ => row,
            };
        }, keep: (s) => const {
          ServerState.nearSleep,
          ServerState.asleep,
        }.contains(serverState(_pings[s.id], now))),
      ],
    );
  }

  Future<void> _setGoal() async {
    final v = await askForm(
      context,
      'هدف الشهر (${hubCurrencyName(HubPrefs.currency)})',
      ['المبلغ، أو 0 لإلغائه'],
      initial: [
        HubPrefs.monthGoal > 0 ? HubPrefs.monthGoal.toStringAsFixed(0) : '',
      ],
    );
    final n = double.tryParse(v?[0] ?? '');
    if (n == null || n < 0) return;
    await HubPrefs.setMonthGoal(n);
    _redraw();
  }

  /// WhatsApp link for a payment row «… · shop name», when we have a phone.
  Uri? _reminder(List<HubShop> shops, String title) {
    final s = shops.where((x) => title.endsWith('· ${x.name}')).firstOrNull;
    final b = s == null ? null : _overview?.bill(s);
    if (s == null || b == null) return null;
    final amount = b['amount'];
    return whatsappReminder(
      b['owner_phone'] as String?,
      s.country,
      s.name,
      dmy(b['next_due']),
      amount: amount == null ? '' : '$amount ${b['currency'] ?? ''}'.trim(),
    );
  }

  /// The shops with a subscription («اشتراك شهري», or the old yearly one).
  List<HubShop> _renewable(List<HubShop> shops) => [
    for (final s in shops)
      if (const {'monthly', 'yearly'}.contains(_overview?.bill(s)?['kind'])) s,
  ];

  Future<void> _renewSheet(List<HubShop> shops) => detailSheet(
    context,
    title: 'تجديد اشتراك سنة',
    rows: [
      if (shops.isEmpty) DRow(title: 'لا توجد محلات'),
      for (final s in shops)
        DRow(
          key: ValueKey('renew_${s.id}'),
          title: s.name,
          end: [
            ActText(
              'جدّد',
              onTap: () {
                Navigator.pop(context);
                _renew(s);
              },
            ),
          ],
        ),
    ],
  );

  /// Payment, then one more year of license, then the PDF invoice.
  Future<void> _renew(HubShop s) async {
    if (blockedByReadOnly(context)) return;
    final hub = widget.hub;
    if (hub == null) return _toast('هذه معاينة، لا يوجد خادم');
    try {
      final link = ShopLink(s, hub);
      final lic = await link.restore() ? await link.license() : null;
      final uuid = lic?['shop_id'];
      if (uuid == null) {
        if (mounted) _toast('تعذّر الاتصال بالمحل، لم يُنفَّذ شيء');
        return;
      }
      if (!mounted) return;
      if (lic!['type'] == 'forever') {
        return _toast('ترخيص هذا المحل دائم، لا يحتاج تجديداً');
      }
      final bill = _overview?.bill(s);
      if (!await recordPayment(context, hub, s, bill)) return;
      final paid = await hub
          .from('payments')
          .select()
          .eq('shop_id', s.id)
          .order('id', ascending: false)
          .limit(1)
          .single();
      final now = DateTime.now();
      final until = _isoDay(
        renewedUntil(DateTime.tryParse('${lic['until'] ?? ''}'), now),
      );
      await link.setLicense(
        '$uuid',
        type: 'until',
        until: until,
        active: true,
        note: '${lic['note'] ?? ''}',
      );
      final due = DateTime.tryParse('${bill?['next_due'] ?? ''}');
      if (due != null) {
        await hub
            .from('billing')
            .update({
              'next_due': _isoDay(DateTime(due.year + 1, due.month, due.day)),
            })
            .eq('shop_id', s.id);
      }
      final pdf = await receiptPdf([
        ('المحل', s.name),
        ('التاريخ', dmy(now.toIso8601String())),
        ('المبلغ', '${paid['amount']} ${paid['currency']}'),
        ('الاشتراك سارٍ حتى', dmy(until)),
      ]);
      await saveBytesFile('invoice-${s.id}-${_isoDay(now)}.pdf', pdf);
      if (!mounted) return;
      _toast('جُدّد الاشتراك وحُفظت الفاتورة');
      _reload();
    } catch (_) {
      if (mounted) _toast('لم يكتمل التجديد، راجع الدفعة والترخيص');
    }
  }

  Future<void> _wake(HubShop s) async {
    final hub = widget.hub;
    if (hub == null) return _toast('هذه معاينة، لا يوجد خادم');
    final status = await pingServer(s.url, s.key);
    if (!mounted) return;
    if (status == 540) {
      // Paused: only the project's owner can resume it, in Supabase.
      return _toast('السيرفر خامل: يشغّله صاحب المحل من حسابه (Resume)');
    }
    if (status == null || status >= 300) {
      return _toast('السيرفر لا يرد الآن، حاول بعد قليل');
    }
    if (!HubPrefs.readOnly) {
      try {
        await hub.from('shop_pings').upsert({
          'shop_id': s.id,
          'status': status,
          'last_ok': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (_) {}
    }
    if (!mounted) return;
    _toast('السيرفر يعمل');
    _reload();
  }

  Future<void> _records(RecordKind kind) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RecordsScreen(hub: widget.hub, kind: kind),
      ),
    );
    await _readExtras();
  }

  /// «أعمالي»: the owner's own lists.
  Widget _work() {
    final open = _leads.where((l) => l['done'] != true).length;
    return Sec(
      key: ValueKey('work'),
      title: 'أعمالي',
      children: [
        for (final (kind, note) in [
          (
            leadsKind,
            _leads.any(waitingTrial)
                ? 'طلب تجربة جديد'
                : open > 0
                ? '$open'
                : '',
          ),
          (expensesKind, ''),
          (remindersKind, ''),
        ])
          DRow(
            key: ValueKey('work_${kind.table}'),
            title: kind.title,
            onTap: () => _records(kind),
            end: [
              if (note.isNotEmpty) EndNote(note),
              ActText('افتح', onTap: () => _records(kind)),
            ],
          ),
      ],
    );
  }

  /// Emergency: pause or resume one shop, with a confirmation.
  Future<void> _emergency(List<HubShop> shops) => detailSheet(
    context,
    title: 'إيقاف طارئ',
    rows: [
      if (shops.isEmpty) DRow(title: 'لا توجد محلات'),
      for (final s in shops)
        () {
          final paused = _overview?.snap(s)?.license?['paused'] == true;
          return DRow(
            key: ValueKey('stop_${s.id}'),
            title: s.name,
            sub: paused ? 'موقوف' : null,
            end: [
              ActText(
                paused ? 'تشغيل' : 'إيقاف',
                color: paused ? null : HubColors.danger,
                onTap: () {
                  Navigator.pop(context);
                  _setShopPaused(s, !paused);
                },
              ),
            ],
          );
        }(),
    ],
  );

  Future<void> _setShopPaused(HubShop s, bool paused) async {
    if (blockedByReadOnly(context)) return;
    final hub = widget.hub;
    if (hub == null) return _toast('هذه معاينة، لا يوجد خادم');
    final ok = await confirmDialog(
      context,
      paused ? 'إيقاف «${s.name}»؟' : 'تشغيل «${s.name}»؟',
      paused
          ? 'يتوقف تطبيق المحل على جميع أجهزته حتى تعيد تشغيله.'
          : 'يعود تطبيق المحل للعمل على أجهزته.',
    );
    if (!ok) return;
    try {
      final link = ShopLink(s, hub);
      final lic = await link.restore() ? await link.license() : null;
      final uuid = lic?['shop_id'];
      if (uuid == null) {
        if (mounted) _toast('تعذّر الاتصال بالمحل، لم يُنفَّذ شيء');
        return;
      }
      await link.setPaused('$uuid', paused);
      if (!mounted) return;
      _toast(paused ? 'أُوقف المحل' : 'عاد المحل للعمل');
      _reload();
    } catch (_) {
      if (mounted) _toast('تعذّر التنفيذ، حاول مرة أخرى');
    }
  }

  /// Shops page search: shops by name or city, then staff e-mails.
  List<Widget> _searchResults(List<HubShop> shops) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final rows = <Widget>[
      for (final s in shops)
        if (s.name.toLowerCase().contains(q) ||
            s.city.toLowerCase().contains(q))
          DRow(
            key: ValueKey('found_${s.id}'),
            title: s.name,
            sub: [
              s.country == 'SA' ? 'السعودية' : 'سوريا',
              if (s.city.isNotEmpty) s.city,
            ].join(' · '),
            onTap: () => _openShop(s),
          ),
      for (final s in shops)
        for (final p in _overview?.snap(s)?.presence ?? const [])
          if ('${p['email']} ${p['platform']}'.toLowerCase().contains(q))
            DRow(
              title: '${p['email'] ?? '—'}',
              ltrTitle: true,
              sub: '${s.name} · ${p['platform'] ?? '—'}',
              onTap: () => _openShop(s, 2),
            ),
    ];
    return [
      Sec(
        children: rows.isEmpty
            ? [DRow(title: 'لا توجد نتائج', titleStyle: mutedStyle)]
            : rows.take(8).toList(),
      ),
    ];
  }
}
