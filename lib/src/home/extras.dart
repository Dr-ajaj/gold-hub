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
    } else {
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
    final missing = {...m1, ...m2};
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
        for (final s in shops)
          () {
            final snap = o.snap(s);
            final score = snap == null ? null : healthScore(snap, now);
            final alerts = snap == null
                ? const <HubAlert>[]
                : alertsFor(snap, now);
            return DRow(
              key: ValueKey('health_${s.id}'),
              dot: score == null
                  ? HubColors.outline
                  : score >= 85
                  ? HubColors.sage
                  : score >= 50
                  ? HubColors.warn
                  : HubColors.danger,
              title: s.name,
              sub: alerts.isEmpty ? null : alerts.first.title,
              onTap: () => _openShop(s),
              end: [EndNote(healthWord(score))],
            );
          }(),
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
