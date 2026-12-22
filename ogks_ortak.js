/* =====================================================
   OGKS ORTAK MODÜL
   Tüm sayfalar bu dosyayı kullanır:
   - demo oturumu ve rol değiştirme çubuğu
   - role göre sol menü
   - örnek veri (gerçek sistemde bu veriler SQL Server'dan, API üzerinden gelir)
   Veriler tarayıcının localStorage alanında saklanır; ilk açılışta örnekle dolar.
   ===================================================== */
var OGKS = (function () {

  /* ---------- kullanıcılar, bireyler, roller ---------- */
  var USERS = [
    { email: 'admin@test.com',  name: 'Yönetici Hesabı', roles: ['Admin'],  care: null },
    { email: 'veli@test.com',   name: 'Fatma Demir',     roles: ['Veli'],   care: [1, 2] },
    { email: 'uzman@test.com',  name: 'Uzm. Ali Yılmaz', roles: ['Uzman'],  care: [1, 3, 4] },
    { email: 'doktor@test.com', name: 'Dr. Selin Aksoy', roles: ['Doktor'], care: [2, 3] }
  ];
  var ROLE_TR = { Admin: 'Yönetici', Veli: 'Veli', Uzman: 'Uzman', Doktor: 'Doktor' };

  // dt = DisabilityTypeID: 1 Otizm, 2 SMA, 3 Zihinsel, 4 Fiziksel
  var PEOPLE = [
    { id: 1, name: 'Ayşe Demir',    dt: 1, birth: '2016-03-12', gender: 'Kız',   dx: 'Otizm Spektrum Bozukluğu', icd: 'F84.0', severity: 'Orta' },
    { id: 2, name: 'Mehmet Kaya',   dt: 2, birth: '2019-07-02', gender: 'Erkek', dx: 'Spinal Müsküler Atrofi Tip 2', icd: 'G12.1', severity: 'Ağır',
      sma: { type: 2, smn1: 'Homozigot delesyon', smn2: 3 } },
    { id: 3, name: 'Zeynep Arslan', dt: 3, birth: '2014-11-23', gender: 'Kız',   dx: 'Zihinsel Yetersizlik', icd: 'F79', severity: 'Hafif' },
    { id: 4, name: 'Emre Çelik',    dt: 1, birth: '2017-01-30', gender: 'Erkek', dx: 'Otizm Spektrum Bozukluğu', icd: 'F84.0', severity: 'Hafif' }
  ];

  var MEDS = [
    { id: 1, person: 1, name: 'Risperidon',            dose: 'Reçeteye göre',       frequency: 'Günde 1, akşam',          route: 'Oral' },
    { id: 2, person: 2, name: 'Evrysdi (risdiplam)',   dose: 'Reçeteye göre',       frequency: 'Günde 1, yemekten sonra', route: 'Oral' },
    { id: 3, person: 2, name: 'D vitamini',            dose: 'Reçeteye göre',       frequency: 'Günde 1',                 route: 'Oral' },
    { id: 4, person: 2, name: 'Spinraza (nusinersen)', dose: 'Hastanede uygulanır', frequency: '4 ayda bir',              route: 'İntratekal' },
    { id: 5, person: 3, name: 'Metilfenidat',          dose: 'Reçeteye göre',       frequency: 'Günde 1, sabah',          route: 'Oral' }
  ];

  // dt:null olan kriz tipleri tüm bireyler için geçerli (Incident_Types tablosu)
  var INC_TYPES = [
    { id: 1, dt: 1, name: 'Meltdown (duyusal/duygusal kriz)' },
    { id: 2, dt: 1, name: 'Kendine zarar verme' },
    { id: 3, dt: 2, name: 'Solunum sıkıntısı' },
    { id: 4, dt: 2, name: 'Aspirasyon' },
    { id: 5, dt: 2, name: 'Düşme / kırık' },
    { id: 6, dt: null, name: 'Nöbet' },
    { id: 7, dt: 3, name: 'Öfke nöbeti' },
    { id: 8, dt: null, name: 'Diğer' }
  ];

  var INSTITUTIONS = { 1: 'Papatya Özel Eğitim ve Rehabilitasyon Merkezi', 2: 'Lale Çocuk Nöroloji Kliniği' };

  /* ---------- tarih yardımcıları ---------- */
  function pad(n) { return String(n).padStart(2, '0'); }
  function ymd(d) { return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); }
  function day(n) { var d = new Date(); d.setDate(d.getDate() + n); return ymd(d); }          // bugünden n gün sonra (YYYY-MM-DD)
  function ago(days, h, m) { var d = new Date(); d.setDate(d.getDate() - days); d.setHours(h, m || 0, 0, 0); return d.toISOString(); }
  function toMin(t) { var a = t.split(':'); return (+a[0]) * 60 + (+a[1]); }
  function fromMin(m) { return pad(Math.floor(m / 60)) + ':' + pad(m % 60); }
  function age(birth) {
    var b = new Date(birth + 'T00:00'), n = new Date(), a = n.getFullYear() - b.getFullYear();
    if (n.getMonth() < b.getMonth() || (n.getMonth() === b.getMonth() && n.getDate() < b.getDate())) a--;
    return a;
  }

  /* ---------- örnek veri (SQL örnek veri dosyalarıyla aynı) ---------- */
  var SEEDS = {
    ogks_appts: function () {
      var id = 1, U = 'uzman@test.com', D = 'doktor@test.com';
      function a(p, s, d, start, dur, status, note) {
        return { id: id++, person: p, spec: s, date: day(d), start: start, end: fromMin(toMin(start) + dur), status: status || 'Planned', note: note || '' };
      }
      return [
        a(1, U, 0, '10:00', 45, '', 'Duyusal entegrasyon seansı'),
        a(2, D, 0, '14:00', 30, '', 'Spinraza sonrası kontrol'),
        a(4, U, 0, '16:00', 45),
        a(4, U, 1, '11:00', 45),
        a(3, D, 3, '09:30', 45, '', 'Rutin kontrol'),
        a(4, U, -1, '15:00', 45, 'Completed'),
        a(2, D, 2, '13:00', 30, 'Cancelled')
      ];
    },

    ogks_incidents: function () {
      return [
        { id: 1, person: 1, type: 1, sev: 6, trig: 'Gürültü, Kalabalık', by: 'Fatma Demir', at: ago(1, 17, 40),
          desc: 'Market kasasında sıra beklerken başladı, yaklaşık 15 dakika sürdü. Sessiz bir köşeye alınıp kulaklık takılınca sakinleşti.' },
        { id: 2, person: 4, type: 2, sev: 7, trig: 'Aktivite geçişi', by: 'Uzm. Ali Yılmaz', at: ago(2, 15, 10),
          desc: 'Seans sonunda oyuncağı bırakması istenince başını masaya vurdu. Yumuşak yüzeye yönlendirildi, 5 dakikada sakinleşti. Aileye bilgi verildi.' },
        { id: 3, person: 4, type: 1, sev: 5, trig: 'Yorgunluk', by: 'Uzm. Ali Yılmaz', at: ago(3, 16, 30),
          desc: 'Günün son seansında ağlama ve yere yatma. Mola verildi, seans kısa tutuldu.' },
        { id: 4, person: 2, type: 3, sev: 6, trig: 'Ağrı / hastalık', by: 'Fatma Demir', at: ago(4, 2, 15),
          desc: 'Gece SpO2 %91\'e düştü. Öksürük destek cihazı ve BiPAP ile toparladı, sabah doktora bilgi verildi.' },
        { id: 5, person: 1, type: 1, sev: 4, trig: 'Rutin değişikliği', by: 'Fatma Demir', at: ago(5, 7, 50),
          desc: 'Okul servisi farklı saatte gelince evden çıkmak istemedi, 10 dakika sürdü. Görsel program kartıyla anlatılınca bindi.' },
        { id: 6, person: 4, type: 1, sev: 3, trig: 'Gürültü', by: 'Uzm. Ali Yılmaz', at: ago(6, 11, 0),
          desc: 'Yan odadaki tadilat sesi sırasında huzursuzluk, kısa süreli kulak kapama ve bağırma.' },
        { id: 7, person: 1, type: 1, sev: 8, trig: 'Kalabalık, Gürültü', by: 'Fatma Demir', at: ago(12, 19, 20),
          desc: 'Doğum günü partisinde başladı, 25 dakika sürdü. Arabaya alınınca sakinleşti. Kalabalık ortamlarda kalma süresi kısaltılacak.' },
        { id: 8, person: 2, type: 5, sev: 5, trig: '', by: 'Fatma Demir', at: ago(21, 10, 0),
          desc: 'Tekerlekli sandalyeden transfer sırasında kaydı, kırık yok. Doktor kontrolünde sorun bulunmadı.' }
      ];
    },

    ogks_side_effects: function () {
      return [
        { id: 1, med: 2, by: 'Fatma Demir', severity: 2, desc: 'Son iki gündür ilacı aldıktan sonra hafif ishal oldu, iştahı biraz azaldı.',
          at: ago(3, 9, 40), doctor: 'Dr. Selin Aksoy',
          feedback: 'Risdiplamda görülebilen bir yan etki. Bol sıvı verin, 3 günden uzun sürerse veya ateş eklenirse kontrole gelin.', fbAt: ago(2, 14, 5) },
        { id: 2, med: 1, by: 'Fatma Demir', severity: 3, desc: 'Akşam dozundan sonra sabah çok uykulu kalkıyor, okulda uyuklama şikâyeti geldi.',
          at: ago(1, 20, 15), doctor: null, feedback: null, fbAt: null },
        { id: 3, med: 5, by: 'Uzm. Ali Yılmaz', severity: 2, desc: 'Seanslarda öğleden sonra belirgin huzursuzluk ve iştahsızlık gözlemlendi.',
          at: ago(0, 11, 30), doctor: null, feedback: null, fbAt: null }
      ];
    },

    ogks_bep: function () {
      var U = 'Uzm. Ali Yılmaz', A = 'Yönetici Hesabı';
      // [birey, hedef, tanım, başlangıç (gün önce), hedef tarihi (gün sonra), durum, puanlayan, [[gün önce, puan, not]...]]
      var raw = [
        [1, 'Sırasını bekleyebilme', 'Grup etkinliğinde ipucu olmadan 2 dakika sırasını bekler.', 70, 50, 'Active', U,
          [[63, 35], [56, 40], [49, 42], [42, 50], [35, 55], [28, 61], [14, 64], [7, 70, 'İpucu olmadan 2 dk bekledi, bir kez sözel hatırlatma gerekti.']]],
        [1, 'Göz teması kurma', 'Selamlaşmada en az 3 saniye göz teması kurar.', 120, -30, 'Achieved', U,
          [[112, 30], [98, 42], [84, 55], [70, 68], [56, 77], [42, 85, 'Ölçüt üç seans üst üste karşılandı, hedef tamamlandı.']]],
        [4, 'Aktivite geçişinde görsel zamanlayıcı kullanma', 'Zamanlayıcı bittiğinde ağlamadan sonraki etkinliğe geçer.', 50, 70, 'Active', U,
          [[45, 20], [38, 25], [31, 35], [24, 38], [17, 45], [10, 52], [3, 49, 'Yorgun bir gündü, puan biraz düştü.']]],
        [4, 'İki kelimelik cümle kurma', 'İsteklerini iki kelimelik cümleyle ifade eder (örn. "su ver").', 60, 60, 'Active', U,
          [[55, 40], [41, 45], [27, 44], [13, 58]]],
        [3, '20 TL\'ye kadar alışveriş hesabı', 'Oyun markette 20 TL\'ye kadar ödeme yapar ve para üstünü hesaplar.', 80, 40, 'Active', U,
          [[77, 50], [63, 55], [49, 60], [35, 58], [21, 66], [7, 72]]],
        [3, 'Bağımsız el yıkama', 'Adım kartlarına bakarak el yıkamayı bağımsız tamamlar.', 90, 20, 'Paused', U,
          [[84, 60], [70, 62, 'Okul tatili nedeniyle ara verildi.']]],
        [2, 'Tablet iletişim panosuyla istek bildirme', 'Parmak veya göz hareketiyle panodan en az 5 isteği seçer.', 40, 80, 'Active', A,
          [[35, 30], [28, 38], [14, 46], [5, 55]]]
      ];
      var goals = [], scores = [], sid = 1;
      raw.forEach(function (r, i) {
        var gid = i + 1;
        goals.push({ id: gid, person: r[0], title: r[1], desc: r[2], start: day(-r[3]), target: day(r[4]), status: r[5], by: r[6] });
        r[7].forEach(function (s) { scores.push({ id: sid++, goal: gid, score: s[1], note: s[2] || '', by: r[6], date: day(-s[0]) }); });
      });
      return { goals: goals, scores: scores };
    },

    ogks_sma: function () {
      var F = 'Fatma Demir', D = 'Dr. Selin Aksoy';
      // [gün önce, saat, SpO2, NIV saati, öksürük cihazı, not]
      var r = [
        [29, 8, 97, 9, 0], [27, 8, 96, 9, 0], [25, 8, 97, 8.5, 0], [23, 8, 96, 9, 1], [21, 8, 97, 9, 0],
        [19, 8, 96, 9.5, 0], [17, 8, 97, 9, 0], [15, 8, 95, 10, 1, 'Hafif burun akıntısı başladı.'], [13, 8, 95, 10, 1],
        [11, 8, 96, 9.5, 1], [9, 8, 96, 9, 0], [7, 8, 95, 10, 1], [5, 8, 94, 11, 1, 'Öksürük arttı, balgam koyu.'],
        [4, 2, 91, 12, 1, 'Gece düşüş: BiPAP ve öksürük cihazıyla 94\'e çıktı, doktora bilgi verildi.'],
        [3, 8, 94, 11, 1], [2, 8, 95, 10, 1], [1, 8, 96, 9.5, 0], [0, 8, 96, 9, 0]
      ];
      var resp = r.map(function (x, i) {
        return { id: i + 1, person: 2, spo2: x[2], niv: x[3], cough: !!x[4], note: x[5] || '', by: F, at: ago(x[0], x[1], 0) };
      });
      var func = [
        [540, 'HFMSE', 18], [420, 'HFMSE', 20], [300, 'HFMSE', 21], [180, 'HFMSE', 23], [60, 'HFMSE', 24, 'Oturma dengesi belirgin iyileşti.'],
        [420, 'RULM', 15], [180, 'RULM', 17], [60, 'RULM', 18]
      ].map(function (x, i) { return { id: i + 1, person: 2, scale: x[1], score: x[2], date: day(-x[0]), by: D, note: x[3] || '' }; });
      var treat = [
        { id: 1, person: 2, name: 'Spinraza (nusinersen)', route: 'İntratekal', date: day(-230), next: day(-110), status: 'Done' },
        { id: 2, person: 2, name: 'Spinraza (nusinersen)', route: 'İntratekal', date: day(-110), next: day(10), status: 'Done' },
        { id: 3, person: 2, name: 'Spinraza (nusinersen)', route: 'İntratekal', date: day(10), next: null, status: 'Planned' }
      ];
      return { resp: resp, func: func, treat: treat };
    },

    ogks_equipment: function () {
      var A = 'Yönetici Hesabı', U = 'Uzm. Ali Yılmaz';
      var items = [
        { id: 1, name: 'Çocuk tekerlekli sandalyesi', type: 'Tekerlekli sandalye', serial: 'TS-1001', status: 'Assigned',    maint: day(20) },
        { id: 2, name: 'Öksürük destek cihazı',        type: 'Solunum cihazı',      serial: 'OD-2001', status: 'Assigned',    maint: day(-3) },
        { id: 3, name: 'BiPAP cihazı',                 type: 'Solunum cihazı',      serial: 'BP-3001', status: 'Assigned',    maint: day(60) },
        { id: 4, name: 'Ağırlıklı yelek',              type: 'Duyusal materyal',    serial: 'AY-4001', status: 'Assigned',    maint: null },
        { id: 5, name: 'Görsel program panosu',        type: 'Eğitim materyali',    serial: 'GP-5001', status: 'Assigned',    maint: null },
        { id: 6, name: 'Ayak bileği ortezi (çift)',    type: 'Ortez',               serial: 'OR-6001', status: 'Available',   maint: day(90) },
        { id: 7, name: 'Duyusal oyun seti',            type: 'Duyusal materyal',    serial: 'DS-7001', status: 'Maintenance', maint: day(-1) },
        { id: 8, name: 'Ayakta durma sehpası',         type: 'Fizyoterapi',         serial: 'AS-8001', status: 'Available',   maint: day(5) }
      ];
      var assigns = [
        { id: 1, eq: 1, person: 2, from: day(-200), to: null,       by: A, note: '' },
        { id: 2, eq: 2, person: 2, from: day(-150), to: null,       by: A, note: 'Evde kullanım için' },
        { id: 3, eq: 3, person: 2, from: day(-300), to: null,       by: A, note: 'Gece kullanımı' },
        { id: 4, eq: 4, person: 1, from: day(-40),  to: null,       by: U, note: '' },
        { id: 5, eq: 5, person: 4, from: day(-30),  to: null,       by: U, note: '' },
        { id: 6, eq: 6, person: 3, from: day(-120), to: day(-60),   by: A, note: 'Ölçü küçüldü, iade edildi' }
      ];
      return { items: items, assigns: assigns };
    },

    ogks_users: function () {
      return [
        { id: 1, name: 'Yönetici Hesabı', email: 'admin@test.com',  role: 'Admin',  inst: 1,    active: true,  care: null },
        { id: 2, name: 'Fatma Demir',     email: 'veli@test.com',   role: 'Veli',   inst: null, active: true,  care: [1, 2] },
        { id: 3, name: 'Uzm. Ali Yılmaz', email: 'uzman@test.com',  role: 'Uzman',  inst: 1,    active: true,  care: [1, 3, 4] },
        { id: 4, name: 'Dr. Selin Aksoy', email: 'doktor@test.com', role: 'Doktor', inst: 2,    active: true,  care: [2, 3] },
        { id: 5, name: 'Fzt. Can Öztürk', email: 'can@test.com',    role: 'Uzman',  inst: 1,    active: true,  care: [2] },
        { id: 6, name: 'Hasan Kaya',      email: 'hasan@test.com',  role: 'Veli',   inst: null, active: true,  care: [2] },
        { id: 7, name: 'Elif Çelik',      email: 'elif@test.com',   role: 'Veli',   inst: null, active: true,  care: [4] },
        { id: 8, name: 'Uzm. Deniz Ak',   email: 'deniz@test.com',  role: 'Uzman',  inst: 1,    active: false, care: [] }
      ];
    }
  };

  function valid(key, v) {
    if (key === 'ogks_bep') return v && Array.isArray(v.goals) && Array.isArray(v.scores);
    if (key === 'ogks_sma') return v && Array.isArray(v.resp) && Array.isArray(v.func) && Array.isArray(v.treat);
    if (key === 'ogks_equipment') return v && Array.isArray(v.items) && Array.isArray(v.assigns);
    return Array.isArray(v);
  }
  function save(key, v) { try { localStorage.setItem(key, JSON.stringify(v)); } catch (e) {} }
  function load(key) {
    var v = null;
    try { v = JSON.parse(localStorage.getItem(key) || 'null'); } catch (e) {}
    if (!valid(key, v)) { v = SEEDS[key](); save(key, v); }
    return v;
  }
  function nextId(list) { return list.reduce(function (m, x) { return Math.max(m, x.id); }, 0) + 1; }

  /* ---------- oturum + demo çubuğu ---------- */
  function user() {
    var u = null, auto = false;
    try { u = JSON.parse(localStorage.getItem('ogks_user') || 'null'); } catch (e) {}
    if (!u || !u.name || !Array.isArray(u.roles)) {
      u = USERS[0]; auto = true;
      save('ogks_user', u);
    }
    var css = document.createElement('style');
    css.textContent =
      '.demobar{display:flex;flex-wrap:wrap;align-items:center;gap:8px 12px;padding:8px 16px;background:#F2B84B;color:#16243A;font-size:14px}' +
      '.demobar label{display:inline;margin:0;font-size:14px;font-weight:400}.demobar b{font-weight:700}' +
      '.demobar select{width:auto;max-width:100%;height:32px;padding:0 8px;border:1px solid #16243A;border-radius:8px;background:#fff;color:#16243A;font:inherit}' +
      '#sideNav a{display:block;padding:10px 12px;border-radius:10px;color:var(--panel-muted);font-weight:500;text-decoration:none}' +
      '#sideNav a:hover{background:rgba(255,255,255,.07);color:var(--panel-ink)}' +
      '#sideNav a.on{background:rgba(255,255,255,.13);color:var(--panel-ink)}' +
      '#sideNav a:focus-visible{outline:3px solid var(--warm);outline-offset:1px}' +
      '@media (max-width:820px){#sideNav a{white-space:nowrap}}';
    document.head.appendChild(css);

    var bar = document.createElement('div'); bar.className = 'demobar';
    bar.setAttribute('role', 'region'); bar.setAttribute('aria-label', 'Demo görünüm');
    var lb = document.createElement('label'); lb.htmlFor = 'demoRole';
    var b = document.createElement('b'); b.textContent = 'Demo görünüm:'; lb.appendChild(b);
    lb.appendChild(document.createTextNode(' sayfaya bu kullanıcı gözüyle bakıyorsunuz'));
    var sel = document.createElement('select'); sel.id = 'demoRole';
    USERS.forEach(function (x) {
      var o = document.createElement('option'); o.value = x.email;
      o.textContent = x.name + ' (' + x.roles.map(function (r) { return ROLE_TR[r]; }).join(', ') + ')';
      if (x.email === u.email) o.selected = true;
      sel.appendChild(o);
    });
    sel.addEventListener('change', function () {
      var x = USERS.filter(function (y) { return y.email === sel.value; })[0];
      save('ogks_user', x);
      window.location.reload();
    });
    bar.appendChild(lb); bar.appendChild(sel);
    if (auto) { var s = document.createElement('span'); s.textContent = 'Giriş yapılmadığı için yönetici olarak açıldı.'; bar.appendChild(s); }
    document.body.insertBefore(bar, document.body.firstChild);
    return u;
  }

  /* ---------- sol menü (role göre) ---------- */
  var ALL = ['Admin', 'Veli', 'Uzman', 'Doktor'];
  var MENU = [
    { k: 'panel',     f: 'ogks-panel.html',     t: 'Genel bakış',      r: ALL },
    { k: 'randevu',   f: 'ogks-randevu.html',   t: 'Randevular',       r: ALL },
    { k: 'bep',       f: 'ogks-bep.html',       t: 'BEP ve eğitim',    r: ['Admin', 'Veli', 'Uzman'] },
    { k: 'kriz',      f: 'ogks-kriz.html',      t: 'Kriz günlüğü',     r: ALL },
    { k: 'ilac',      f: 'ogks-ilac.html',      t: 'İlaç ve yan etki', r: ['Admin', 'Veli', 'Doktor'] },
    { k: 'sma',       f: 'ogks-sma.html',       t: 'SMA takip',        r: ['Admin', 'Veli', 'Doktor'] },
    { k: 'cihaz',     f: 'ogks-cihaz.html',     t: 'Cihaz zimmet',     r: ['Admin', 'Uzman'] },
    { k: 'kullanici', f: 'ogks-kullanici.html', t: 'Kullanıcılar',     r: ['Admin'] }
  ];
  function canOpen(u, key) {
    var m = MENU.filter(function (x) { return x.k === key; })[0];
    return !m || m.r.some(function (r) { return u.roles.indexOf(r) > -1; });
  }
  function nav(u, current) {
    var n = document.getElementById('sideNav'); if (!n) return;
    n.textContent = '';
    MENU.forEach(function (m) {
      if (!canOpen(u, m.k)) return;
      var a = document.createElement('a'); a.href = m.f; a.textContent = m.t;
      if (m.k === current) { a.className = 'on'; a.setAttribute('aria-current', 'page'); }
      n.appendChild(a);
    });
  }

  function myPeople(u) { return PEOPLE.filter(function (p) { return u.care === null || (u.care || []).indexOf(p.id) > -1; }); }
  function person(id) { return PEOPLE.filter(function (p) { return p.id === id; })[0]; }
  function logout() { try { localStorage.removeItem('ogks_user'); } catch (e) {} window.location.href = 'ogks-giris.html'; }

  /* ---------- küçük DOM yardımcıları ---------- */
  function el(tag, cls, txt) { var e = document.createElement(tag); if (cls) e.className = cls; if (txt != null) e.textContent = txt; return e; }
  function fill(sel, items, val, label) {
    sel.textContent = '';
    items.forEach(function (it) { var o = document.createElement('option'); o.value = val(it); o.textContent = label(it); sel.appendChild(o); });
  }
  var tTimer = null;
  function toast(msg) {
    var t = document.getElementById('toast'); if (!t) return;
    t.textContent = msg; t.hidden = false; clearTimeout(tTimer); tTimer = setTimeout(function () { t.hidden = true; }, 2600);
  }
  function dateText(s, opt) {
    var d = s.length <= 10 ? new Date(s + 'T00:00') : new Date(s);
    return d.toLocaleDateString('tr-TR', opt || { day: 'numeric', month: 'long', year: 'numeric' });
  }

  /* ---------- tek serili çizgi grafik (zaman ekseni) ----------
     pts:  [{ t: 'YYYY-MM-DD' veya ISO tarih, v: sayı, note: '', warn: true/false }]
     opts: { min, max, ticks: [..], ref: sayı, unit: '', label: 'ekran okuyucu metni' } */
  function lineChart(box, pts, opts) {
    var NS = 'http://www.w3.org/2000/svg';
    function sv(tag, a, txt) { var e = document.createElementNS(NS, tag); for (var k in a) e.setAttribute(k, a[k]); if (txt != null) e.textContent = txt; return e; }
    function ts(p) { return (p.t.length <= 10 ? new Date(p.t + 'T00:00') : new Date(p.t)).getTime(); }
    box.textContent = '';
    if (pts.length < 2) { box.appendChild(el('div', 'empty', 'Grafik için en az 2 kayıt gerekiyor.')); return; }
    pts = pts.slice().sort(function (a, b) { return ts(a) - ts(b); });
    // genişlik kutunun gerçek genişliği: yazılar her ekranda aynı boyutta kalır
    var W = Math.max(300, Math.round(box.clientWidth || 640)), H = 240, L = 40, R = 44, T = 14, B = 30, min = opts.min, max = opts.max, unit = opts.unit || '';
    var t0 = ts(pts[0]), span = Math.max(ts(pts[pts.length - 1]) - t0, 864e5);
    function x(p) { return L + (ts(p) - t0) / span * (W - L - R); }
    function y(v) { return T + (max - v) / (max - min) * (H - T - B); }
    var svg = sv('svg', { viewBox: '0 0 ' + W + ' ' + H, role: 'img', 'aria-label': opts.label || '' });
    (opts.ticks || [min, max]).forEach(function (v) {
      svg.appendChild(sv('line', { x1: L, x2: W - R, y1: y(v), y2: y(v), 'class': 'gl' }));
      svg.appendChild(sv('text', { x: L - 8, y: y(v) + 4, 'text-anchor': 'end', 'class': 'ax' }, v));
    });
    if (opts.ref != null) svg.appendChild(sv('line', { x1: L, x2: W - R, y1: y(opts.ref), y2: y(opts.ref), 'class': 'ref' }));
    var idx = [0]; if (pts.length > 2) idx.push(Math.floor((pts.length - 1) / 2)); idx.push(pts.length - 1);
    idx.forEach(function (i, k) {
      svg.appendChild(sv('text', { x: x(pts[i]), y: H - 8, 'text-anchor': k === 0 ? 'start' : (k === idx.length - 1 ? 'end' : 'middle'), 'class': 'ax' },
        dateText(pts[i].t, { day: 'numeric', month: 'short' })));
    });
    svg.appendChild(sv('path', { d: pts.map(function (p, i) { return (i ? 'L' : 'M') + x(p).toFixed(1) + ' ' + y(p.v).toFixed(1); }).join(' '), 'class': 'ln' }));
    pts.forEach(function (p) { svg.appendChild(sv('circle', { cx: x(p), cy: y(p.v), r: 4, 'class': 'pt' + (p.warn ? ' warn' : '') })); });
    var lp = pts[pts.length - 1];
    svg.appendChild(sv('text', { x: x(lp) + 10, y: y(lp.v) + 4, 'class': 'lbl' }, unit === '%' ? '%' + lp.v : lp.v));
    var tip = el('div', 'tip'); tip.hidden = true; tip.setAttribute('aria-hidden', 'true');
    pts.forEach(function (p) {
      var val = unit === '%' ? '%' + p.v : p.v + (unit ? ' ' + unit : '');
      var h = sv('circle', { cx: x(p), cy: y(p.v), r: 14, 'class': 'hit', tabindex: 0, 'aria-label': dateText(p.t) + ': ' + val });
      function show() {
        tip.textContent = ''; tip.appendChild(el('b', null, val)); tip.appendChild(document.createTextNode(' · ' + dateText(p.t)));
        if (p.note) { tip.appendChild(el('br')); tip.appendChild(document.createTextNode(p.note.length > 48 ? p.note.slice(0, 47) + '…' : p.note)); }
        tip.hidden = false;
        var bw = box.clientWidth, tw = tip.offsetWidth, px = Math.max(tw / 2 + 4, Math.min(bw - tw / 2 - 4, x(p) / W * bw));
        tip.style.left = px + 'px'; tip.style.top = (y(p.v) / H * box.clientHeight) + 'px';
      }
      function hide() { tip.hidden = true; }
      h.addEventListener('mouseenter', show); h.addEventListener('focus', show);
      h.addEventListener('mouseleave', hide); h.addEventListener('blur', hide);
      svg.appendChild(h);
    });
    box.appendChild(svg); box.appendChild(tip);
  }

  return {
    USERS: USERS, ROLE_TR: ROLE_TR, PEOPLE: PEOPLE, MEDS: MEDS, INC_TYPES: INC_TYPES, INSTITUTIONS: INSTITUTIONS, MENU: MENU,
    pad: pad, ymd: ymd, day: day, ago: ago, toMin: toMin, fromMin: fromMin, age: age,
    load: load, save: save, nextId: nextId,
    user: user, nav: nav, canOpen: canOpen, myPeople: myPeople, person: person, logout: logout,
    el: el, fill: fill, toast: toast, dateText: dateText, lineChart: lineChart
  };
})();
