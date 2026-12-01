# -*- coding: utf-8 -*-
"""Build the My Sound Alarm landing page (docs/) for GitHub Pages.

One content dict per language -> one static HTML page per language.
  en -> docs/index.html (also x-default)
  ja -> docs/ja/index.html
  other languages (scripts/site/i18n_pages.py) -> docs/<path>/index.html
Run:  python3 scripts/site/build_site.py
Re-run after editing copy. support.html / privacy.html are not touched.
"""
import html
import re
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from i18n_pages import LOCALES  # noqa: E402
from i18n_docs import EMAIL, HOWTO, PRIVACY, SUPPORT, UPDATED  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "docs")
BASE = "https://mysoundalarm.com/"
APP_ID = "6760616800"
# Campaign link from App Store Connect (App Analytics > campaign link, campaign "website"):
# installs from this site show up as the "website" campaign in App Analytics > Sources.
# One campaign for all languages (a campaign needs 5+ installs to show; the language split is in PostHog).
APP_STORE_URL = f"https://apps.apple.com/app/apple-store/id{APP_ID}?pt=128010919&ct=website&mt=8"
# PostHog project for the website (public "phc_" key). Empty = no tracking.
POSTHOG_KEY = "phc_uuFAFy25bfEjsVPtVzRBdAiy8yyPLi7NB75MGSQeGXEo"
POSTHOG_HOST = "https://us.i.posthog.com"

PAGES = {
    "en": {
        "path": "",
        "html_lang": "en", "og_locale": "en_US", "lang_name": "English", "as_of_fmt": "as of {y}-{m}-{d}",
        "title": "My Sound Alarm: set part of a song or a video's sound as your iPhone alarm",
        "meta": "My Sound Alarm is an iPhone alarm clock app that wakes you up to your favorite part of a song or the sound from a video. Pick the part on a waveform and it repeats until you stop it. Its alarms are scheduled with Apple's AlarmKit (iOS 26), so they ring in Silent mode and when a Focus is on.",
        "badge_alt": "Download on the App Store",
        "hero_title": "Wake up to your favorite part of a song",
        "hero_body": "An iPhone alarm clock app that wakes you up to your favorite part of a song or the sound from a video. The part you choose plays on repeat until you stop it.",
        "hero_stats": "★{avg} · {count} App Store ratings · {fired}+ alarms rung",
        "req": "Rings in Silent mode and when a Focus is on. For iPhone with iOS\u00a026 or later.",
        "wave_label": "Chorus 0:42–1:12",
        "wave_caption": "Only this part plays, over and over, until you turn it off.",
        "s1_title": "Choose the part",
        "s1_body": "Open an audio file, a song in the Music app, a recording of your own voice, or a video you saved, and select a range on the waveform. Keep just the chorus or the whole song (up to 10 minutes from a video). When it reaches the end, it starts again.",
        "s1_img_alt": "The trim screen: a waveform with a 32-second section selected",
        "s2_title": "Rings in Silent mode",
        "s2_body": "It uses AlarmKit, the alarm system Apple introduced in iOS 26, so it rings in Silent mode, with a Focus on, and when the app is closed. It appears on the Lock Screen like the Clock app.",
        "s3_title": "A different song each time",
        "s3_body": "Group your own sounds into a playlist and wake up to a different song each time. Choose in order, shuffle, or one random song.",
        "voices_title": "From the App Store",
        "rating_summary": "{count} ratings on the App Store from {regions} countries and regions, {as_of}.",
        "stars_label": "{n} out of 5 stars",
        "usage_line": "More than {fired} alarms have rung with My Sound Alarm, in over {regions} countries and regions in the last 30 days ({as_of}).",
        "voices_note": "Every written review so far, in the reviewer's own words (one shortened to its title). Translations are ours.",
        "fixed_in_note": "This issue was fixed in {version}.",
        "faq_title": "Questions",
        "faq": [
            ("How do I set a song as my alarm on iPhone?",
             "The built-in Clock app can play a song from your library, but always from the beginning. With My Sound Alarm, open an audio file (MP3, AAC, WAV or M4A) or a video, select the part you want on the waveform, and save it as the alarm sound."),
            ("Can I use songs from Apple Music or Spotify?",
             "No. Songs from streaming services are protected and can't be imported. You can use songs in the Music app that are downloaded to the iPhone, such as songs imported from a CD or bought on the iTunes Store, as well as audio files saved in the Files app, recordings of your voice, and videos in your photo library."),
            ("Will the alarm start from the chorus every morning?",
             "Yes. The part you choose is saved as the alarm sound, so a repeating alarm starts from that part every time it rings, and plays it over and over until you stop it. With a playlist, a different chorus plays each time."),
            ("Can I use the sound from a video?",
             "Yes. Choose a video from your photo library or the Files app. The app pulls the audio out of the video, and you choose which part plays."),
            ("Is there a 30-second limit, like GarageBand ringtones?",
             "No. Ringtones made in GarageBand can be up to 30 seconds. My Sound Alarm takes up to 10 minutes from a video, and long audio files can be imported as they are. You can keep just the chorus or use the whole song."),
            ("Will it ring in Silent mode, when a Focus is on, or with the app closed?",
             "Yes, as long as you allow alarms when My Sound Alarm asks the first time you open it. Its alarms are scheduled with Apple's AlarmKit, so the app doesn't need to be running."),
            ("How do I make the alarm louder?",
             "My Sound Alarm's alarms use the same volume as the Clock app: Settings > Sounds & Haptics > Ringtone and Alerts. Turn on Change with Buttons to use the volume buttons. The volume in Control Center is for music and videos and doesn't change alarm volume."),
            ("How is this different from \"Use as Ringtone\" in the Files app on iOS 26?",
             "On iOS 26 and later, the Files app can turn an MP3 or M4A of 30 seconds or less into a ringtone, and you can pick it as an alarm sound. It can't trim, and longer files can't be used. My Sound Alarm lets you choose any part of a long song or video on the waveform and play up to 10 minutes."),
            ("I picked a song in the Clock app, so why does the alarm play the default sound?",
             "When you pick an Apple Music song in the Clock app, the alarm can fall back to the default sound, for example if the song isn't downloaded to the iPhone. My Sound Alarm stores the sounds you import on the iPhone and plays them from there, so streaming or download status doesn't matter."),
            ("Can I use a song for the wake-up alarm in my Sleep Schedule?",
             "The wake-up alarm in the Health app's Sleep Schedule doesn't offer songs or sounds you made. To wake up to a song or the sound from a video, set the alarm in My Sound Alarm."),
        ],
        "end_title": "Tomorrow morning, wake up to your favorite chorus.",
        "made_by": "Made by tkys, an independent developer in Japan.",
        "footer_support": "Support",
        "footer_privacy": "Privacy Policy",
    },
    "ja": {
        "path": "ja/",
        "html_lang": "ja", "og_locale": "ja_JP", "lang_name": "日本語", "as_of_fmt": "{y}年{m}月{d}日時点",
        "title": "My Sound Alarm｜好きな曲のサビを iPhone のアラームに｜動画の音も",
        "meta": "好きな曲のサビや動画の音を iPhone のアラームにできるアラーム アプリ。波形で選んだ部分が、止めるまでくり返し鳴ります。GarageBand なしで音声ファイルや動画から作れます。iOS 26 の AlarmKit で登録するので、マナーモードや集中モードでも鳴ります。",
        "badge_alt": "App Store からダウンロード",
        "hero_title": "好きな曲のサビで起きる",
        "hero_body": "曲のサビなど、いちばん好きな部分や動画の音を iPhone のアラームに。止めるまで、くり返し鳴ります。GarageBand なしで、音声ファイルや動画から作れます。",
        "hero_stats": "★{avg}・App Store の評価{count}件・鳴ったアラーム{fired}回以上",
        "req": "マナーモードや集中モードでも鳴ります。iOS\u00a026 以降の iPhone 向け。",
        "wave_label": "サビ 0:42–1:12",
        "wave_caption": "止めるまで、この部分だけがくり返し鳴ります。",
        "s1_title": "サビなど、鳴らす部分を選ぶ",
        "s1_body": "音声ファイル、ミュージックアプリの曲、自分で録音した声、保存した動画を開いて、波形の上で範囲を選ぶだけ。サビだけを切り出しても、1曲まるごとでもかまいません（動画は最長10分）。最後まで鳴ったら、また最初から鳴ります。",
        "s1_img_alt": "切り出し画面：波形の中で33秒ぶんを選んだところ",
        "s2_title": "マナーモードでも鳴る",
        "s2_body": "Apple が iOS 26 で用意したアラームの仕組み（AlarmKit）を使うので、マナーモードや集中モード、アプリを閉じているときも鳴ります。ロック画面には時計アプリと同じように表示されます。",
        "s3_title": "鳴るたびに違う曲で",
        "s3_body": "自分の音をプレイリストにまとめると、鳴るたびに違う曲で起きられます。順番どおり・シャッフル・1曲ランダムから選べます。",
        "voices_title": "App Store のレビュー",
        "rating_summary": "App Store で {regions} の国と地域から {count} 件の評価（{as_of}）。",
        "stars_label": "5 点中 {n} 点",
        "usage_line": "My Sound Alarm で鳴ったアラームは {fired} 回以上。直近30日では {regions} 以上の国と地域で使われています（{as_of}）。",
        "voices_note": "これまでに書かれたレビューを原文のまま載せています（1件はタイトルのみ）。訳は当サイトによるものです。",
        "fixed_in_note": "この不具合は {version} で直しました。",
        "faq_title": "よくある質問",
        "faq": [
            ("iPhone で好きな曲をアラームにするには？",
             "iPhone 標準の時計アプリでもライブラリの曲を選べますが、鳴るのは曲の頭からです。My Sound Alarm なら、音声ファイル（MP3・AAC・WAV・M4A）や動画を開いて、波形で好きな部分を選び、アラームの音として保存できます。"),
            ("Apple Music や Spotify の曲は使えますか？",
             "使えません。配信サービスの曲は保護されているため取り込めません。ミュージックアプリの曲のうち、CD から取り込んだ曲や iTunes Store で購入した曲など iPhone にダウンロードされているもの、ファイルアプリに保存した音声ファイル、自分で録音した声、写真ライブラリの動画が使えます。"),
            ("毎朝サビから鳴らせますか？",
             "鳴らせます。選んだ部分がアラームの音として保存されるので、繰り返しのアラームなら毎回その部分の頭から鳴り、止めるまでくり返します。プレイリストにすると、鳴るたびに違うサビで起きられます。"),
            ("動画の音もアラームにできますか？",
             "できます。写真ライブラリやファイルアプリから動画を選ぶと、音声を取り出します。どの部分を鳴らすかも選べます。"),
            ("GarageBand で作る着信音のような30秒の制限はありますか？",
             "ありません。GarageBand で作る着信音は30秒までですが、My Sound Alarm では動画から最長10分、長い音声ファイルもそのまま取り込めます。サビだけを切り出すことも、1曲まるごと使うこともできます。"),
            ("マナーモードや集中モード、アプリを閉じているときも鳴りますか？",
             "My Sound Alarm を最初に開いたときに出る「アラーム」の許可をオンにしていれば鳴ります。Apple の AlarmKit でアラームを登録するので、アプリが起動していなくても鳴ります。"),
            ("アラームの音を大きくするには？",
             "My Sound Alarm のアラームの音量も、時計アプリと同じく「設定 → サウンドと触覚 →『着信音と通知音』」で決まります。「ボタンで変更」をオンにすると、本体の音量ボタンでも変えられます。コントロールセンターの音量は音楽や動画の音量で、アラームには効きません。"),
            ("祝日は鳴らさないようにできますか？",
             "できます（1.8.2 以降）。繰り返しのアラームの設定で「祝日は鳴らさない」をオンにします。日付を選んで鳴らさないことや、すべてのアラームをしばらく鳴らさないこともできます。"),
            ("iOS 26 のファイルアプリの「着信音として使用」とは何が違いますか？",
             "iOS 26 以降は、ファイルアプリの共有メニューから 30 秒以内の MP3・M4A を着信音にでき、アラームの音としても選べます。ただし切り取りはできず、30 秒を超えるファイルは使えません。My Sound Alarm なら、長い曲や動画から好きな部分を波形で選び、最長 10 分まで鳴らせます。"),
            ("時計アプリで曲を選んだのに、標準の音で鳴るのはなぜですか？",
             "時計アプリで Apple Music の曲を選んだ場合、曲が端末にダウンロードされていないなどの理由で、標準の音に戻ることがあります。My Sound Alarm は取り込んだ音を iPhone の中に保存して鳴らすので、配信サービスやダウンロードの状態には左右されません。"),
            ("睡眠スケジュールの「起床アラーム」でも好きな曲を使えますか？",
             "ヘルスケアの睡眠スケジュールにある起床アラームでは、曲や自分で作った音は選べません。好きな曲や動画の音で起きたいときは、My Sound Alarm でアラームを作ってください。"),
        ],
        "end_title": "明日の朝は、好きなサビで起きる。",
        "made_by": "日本の個人開発者 tkys がつくっています。",
        "footer_support": "サポート",
        "footer_privacy": "プライバシーポリシー",
    },
}

# Written App Store reviews, quoted as written (reviewer names left out).
# "tr" = our translation into the page language; omitted when the review is already in it.
# Only the title of the Spanish review is quoted: its body uses a word we keep off the site.
REVIEWS = [{'id': 'US',
  'stars': 5,
  'cc': 'US',
  'date': '2026-11',
  'lang': 'en',
  'title': 'Amazing app great customization',
  'body': 'Great customization',
  'tr': {'ja': '素晴らしいアプリ。カスタマイズがとてもいい'}},
 {'id': 'IN',
  'stars': 5,
  'cc': 'IN',
  'date': '2026-11',
  'lang': 'en',
  'title': 'Great App, Outstanding Performance (Genuine Review by the user of this App!!!) NOT FAKE OR PAID REW',
  'body': 'I can use my custom sound as ringtone instead of paying my assests to Apple for just some selected tones, I genuinely love this App a great salute '
          'to the developer, there is no other app this in the App Store this app need some publicity, and once again Thanks to the developer for making such '
          'a great App.',
  'tr': {'ja': '素晴らしいアプリ、卓越した性能（このアプリの利用者による本物のレビュー!!! 偽物でも、お金をもらって書いたものでもありません）\n'
               '決まった着信音のために Apple にお金を払う代わりに、自分の音を着信音として使えます。このアプリが本当に好きです。開発者に大きな拍手を。App Store '
               'にこれ以外に同じアプリはありません。もっと知られてほしいです。改めて、こんな素晴らしいアプリを作ってくれてありがとうございます。'}},
 {'id': 'JP1',
  'stars': 4,
  'cc': 'JP',
  'date': '2026-11',
  'lang': 'ja',
  'title': '気になったところが…',
  'body': 'とても使いやすくものすごく便利なのですが１個気になるところが… アラームを全て止めたのにも関わらず鳴ってしまうのはどうしたらいいんでしょうか？やはりそこは不具合なのでしょうか？でしたら改善もお願いしたいです。',
  'fixed_in': '1.8.1',
  'tr': {'en': 'A few things I noticed…\n'
               'It’s very easy to use and extremely convenient, but there’s one thing that bothers me… Even after I stopped all the alarms, they still ring. '
               'What should I do? Is this a bug? If so, I’d appreciate a fix.'}},
 {'id': 'ES1',
  # 11/15 に本人が ★2 →★5 に書き直した（1.8.1 の修正と 11/11 の返信のあと）。
  # 末尾の「y sin pagar nada」は LP で「無料」を書かない方針のため「…」で切って引用する。
  'stars': 5,
  'cc': 'ES',
  'date': '2026-11',
  'lang': 'es',
  'title': 'Ya se me ha solucionado el problema',
  'body': 'Efectivamente, después de actualizar la app se me soluciona el problema de las alarmas que sonaban de vez en cuando. Me parece una de las mejores '
          'apps de alarmas que hay porque puedes despertarte con tu música favorita…',
  'fixed_in': '1.8.1',
  'tr': {'ja': 'もう問題は解決しました\nたしかに、アプリをアップデートしたら、ときどき勝手に鳴っていたアラームの問題が直りました。好きな音楽で目覚められるので、いまあるアラームアプリの中でも最高のひとつだと思います…',
         'en': 'The problem is fixed now\n'
               'Indeed, after updating the app, the problem with alarms that went off now and then is fixed. I think it’s one of the best alarm apps out there '
               'because you can wake up to your favorite music…'}},
 {'id': 'PH',
  'featured': True,
  'stars': 5,
  'cc': 'PH',
  'date': '2026-10',
  'lang': 'en',
  'title': '10/10',
  'body': 'My SoundAlarm has been incredibly helpful, and I genuinely appreciate the brilliant minds behind it. It’s impressive to see such a thoughtful and '
          'advanced feature implemented on iOS. Customizing alarm sounds has always been surprisingly difficult on iOS, so having a solution like this is '
          'truly a game-changer. Thank you to the developers for making something that solves a problem many ios users have struggled with!',
  'tr': {'ja': '10/10\n'
               'My Sound Alarm には本当に助けられました。作ってくれた開発者のみなさんに心から感謝しています。iOS でこんなに丁寧で先進的な機能が使えるのはすごいことです。iOS でアラームの音を変えるのは思っていた以上に難しかったので、このアプリがあるのは本当に画期的です。多くの '
               'iOS ユーザーが困ってきた問題を解決してくれて、ありがとうございます！'}},
 {'id': 'KR2',
  'stars': 5,
  'cc': 'KR',
  'date': '2026-10',
  'lang': 'ko',
  'title': '넘 조아여',
  'body': '안녕하세요!\n'
          '갠적으로 전 하투하를 좋아하는데,,💫\n'
          '아이폰 알람에서는 노래 길이가\n'
          '짧게만 알람설정이 가능하더라구요.\n'
          '그래서 찾아보다 이 앱을 찾았어요!\n'
          '여기서는 폰을 잘 못쓰는 저 조차도\n'
          '영상촬영을 해서 너무나도 쉽게\n'
          '알람을 정할 수 있어요!! 🎀🎀\n'
          '내 최애 노래를 들으며 일어나니깐\n'
          '좋은게 한둘이 아니네요,, 😌',
  'tr': {'ja': 'すごくいい\n'
               'こんにちは！個人的に好きなグループがいるんですが、iPhone のアラームでは曲を短くしか設定できなくて。それで探していたら、このアプリを見つけました！ここでは、スマホが得意じゃない私でも、動画を撮るだけでとても簡単にアラームを設定できます!! 🎀🎀 '
               '大好きな曲を聴きながら起きられるので、いいことがひとつやふたつじゃありません 😌',
         'en': 'So good\n'
               'Hi! I have a group I really love, but the iPhone alarm only lets you set a short part of a song. So I searched and found this app! Here, even '
               'I, who isn’t good with phones, can set an alarm so easily just by recording a video!! 🎀🎀 Waking up to my favorite song is good in more ways '
               'than one 😌'}},
 {'stars': 5,
  'cc': 'KR',
  'date': '2026-09',
  'lang': 'en',
  'title': 'This app is the goat.',
  'body': 'It contains what i really wanted, thank you for creating this app.',
  'tr': {'ja': '最高のアプリ。本当にほしかったものが入っていました。作ってくれてありがとう。'}},
 {'stars': 3,
  'cc': 'FR',
  'date': '2026-09',
  'lang': 'fr',
  'title': 'Enlever les vibrations',
  'body': 'Super application qui fonctionne très bien, même en mode avion, ne pas déranger etc Seul bémol il est impossible depuis l’application d’enlever les '
          'vibrations ou de les modifier',
  'tr': {'ja': 'とてもよく動くアプリ。機内モードやおやすみモードでも鳴ります。唯一の難点は、アプリからバイブレーションを切ったり変えたりできないこと。',
         'en': "A great app that works very well, even in Airplane mode, Do Not Disturb and so on. The one drawback: you can't turn off or change the "
               'vibration from the app.'}},
 {'stars': 5, 'cc': 'ES', 'date': '2026-08', 'lang': 'en', 'title': 'Simply what I want for an alarm clock', 'body': '', 'tr': {'ja': '目覚ましに求めていたものそのもの'}}]

COUNTRY = {
    "ja": {"KR": "韓国", "FR": "フランス", "ES": "スペイン", "PH": "フィリピン", "US": "アメリカ", "IN": "インド", "JP": "日本"},
    "en": {"KR": "South Korea", "FR": "France", "ES": "Spain", "PH": "Philippines", "US": "United States", "IN": "India", "JP": "Japan"},
}
STOREFRONTS = ("us jp gb ca au de fr es it nl se no dk fi pl cz pt br mx ar cl co kr tw hk cn sg th vn id my ph in "
               "sa ae eg tr ru ua il za nz at ch be ie gr hu ro sk").split()
# Star breakdown from App Store Connect > Ratings and Reviews (all countries and regions).
# The public lookup API lags and has no breakdown, so update this by hand from ASC.
RATINGS_ASC = {"as_of": "2026-11-15", "counts": {5: 83, 4: 8, 3: 2, 2: 1, 1: 3}}
# Usage from PostHog (store installs only; dev/simulator/TestFlight excluded). Update by hand monthly.
# fired: alarm_fired since tracking began (2026-07-26), so the real total is higher -> "or more".
# regions: countries/regions with active users in the last 30 days (113 on 2026-12-01; the page shows 110).
USAGE = {"as_of": "2026-12-01", "fired": 60000, "regions": 110}
# Used when the App Store can't be reached at build time (2026-11-15).
RATINGS_FALLBACK = {"count": 97, "avg": 4.7, "regions": 23}


def fetch_ratings():
    """Sum star ratings across storefronts so the number on the page is current at build time."""
    import ssl
    import urllib.request
    total = weighted = regions = 0
    try:
        ctx = ssl.create_default_context()
        for cc in STOREFRONTS:
            url = f"https://itunes.apple.com/lookup?id={APP_ID}&country={cc}"
            res = json.load(urllib.request.urlopen(url, timeout=10, context=ctx)).get("results") or []
            n = res[0].get("userRatingCount", 0) if res else 0
            if n:
                total += n
                weighted += n * res[0]["averageUserRating"]
                regions += 1
    except Exception as e:  # offline, TLS, rate limit
        print("ratings: using fallback,", e)
        return RATINGS_FALLBACK
    if not total:
        return RATINGS_FALLBACK
    # The public lookup lags behind App Store Connect; never show fewer ratings than ASC's breakdown.
    asc = RATINGS_ASC["counts"]
    asc_total = sum(asc.values())
    if asc_total > total:
        return {"count": asc_total, "avg": round(sum(k * v for k, v in asc.items()) / asc_total, 1), "regions": regions}
    return {"count": total, "avg": round(weighted / total, 1), "regions": regions}


def stars(n):
    return "★" * n + "☆" * (5 - n)


def review_parts(v, lang, c):
    """Stars, caption and quote (original + our translation) for one review."""
    tr = v["tr"].get(lang) or c.get("review_tr", {}).get(v.get("id", v["cc"]))
    if v["lang"] == c["html_lang"].split("-")[0]:
        tr = None  # already in the page language
    original = f'<b>{esc(v["title"])}</b>' + (f'<br>{esc(v["body"]).replace(chr(10), "<br>")}' if v["body"] else "")
    # dir=auto: a Latin-script review keeps its own direction inside an RTL page
    quote = f'<p class="orig" lang="{v["lang"]}" dir="auto">{original}</p>'
    if tr:
        quote += f'<p class="tr">{esc(tr).replace(chr(10), "<br>")}</p>'
    if v.get("fixed_in"):
        note = c.get("fixed_in_note", "Fixed in {version}.").format(version=v["fixed_in"])
        quote += f'<p class="fixed">{esc(note)}</p>'
    country = COUNTRY.get(lang, {}).get(v["cc"]) or c["countries"][v["cc"]]
    meta = f'{country} · {v["date"]}'
    star = f'<span class="stars" aria-label="{c["stars_label"].format(n=v["stars"])}">{stars(v["stars"])}</span>'
    return star, meta, quote


def number(c, value):
    sep = {"fr": "\u202f", "pl": "\u00a0", "cs": "\u00a0", "de": ".", "es": ".", "pt-BR": ".", "it": ".", "nl": "."}.get(c["html_lang"], ",")
    return f"{value:,}".replace(",", sep)


def usage_line(c, as_of):
    fired = number(c, USAGE["fired"])
    y, m, d = USAGE["as_of"].split("-")
    return c["usage_line"].format(fired=fired, regions=USAGE["regions"], as_of=c["as_of_fmt"].format(y=int(y), m=int(m), d=int(d)))


def hero_stats_html(c, ratings):
    """One muted line under the App Store badge: rating, review count and alarms rung."""
    avg = f'{ratings["avg"]:.1f}'
    fired = number(c, USAGE["fired"])
    return f'<p class="hstats">{esc(c["hero_stats"].format(avg=avg, count=ratings["count"], fired=fired))}</p>'



def featured_html(lang, c):
    """One real review, near the top, that says what the app is for in the user's own words."""
    v = next((r for r in REVIEWS if r.get("featured")), None)
    if not v:
        return ""
    star, meta, quote = review_parts(v, lang, c)
    return (f'<figure class="featured"><blockquote>{quote}</blockquote>'
            f'<figcaption>{star}<span class="rmeta">{esc(meta)} · App Store</span></figcaption></figure>')


def reviews_html(lang, c, r):
    items = []
    for v in REVIEWS:
        star, meta, quote = review_parts(v, lang, c)
        items.append(f'<li>{star}<span class="rmeta">{esc(meta)}</span>{quote}</li>')
    counts = RATINGS_ASC["counts"]
    total = sum(counts.values())
    avg = sum(k * v for k, v in counts.items()) / total
    top = max(counts.values())
    bars = "".join(
        f'<div class="bar"><span class="bl" aria-hidden="true">{"★" * k}</span>'
        f'<span class="bt"><span class="bf" style="width:{counts[k] / top * 100:.1f}%"></span></span>'
        f'<span class="bn">{counts[k]}</span></div>'
        for k in (5, 4, 3, 2, 1)
    )
    y, m, d = RATINGS_ASC["as_of"].split("-")
    as_of = c["as_of_fmt"].format(y=int(y), m=int(m), d=int(d))
    summary = c["rating_summary"].format(count=total, regions=r["regions"], as_of=as_of)
    score = (f'<div class="score" role="img" aria-label="{esc(c["stars_label"].format(n=f"{avg:.1f}"))}">'
             f'<div class="big">{avg:.1f}</div><div class="bigstars" aria-hidden="true">★★★★★</div></div>')
    return (f'<section class="voices"><h2>{esc(c["voices_title"])}</h2>'
            f'<div class="rating">{score}<div class="bars">{bars}</div></div>'
            f'<p class="rsum">{esc(summary)}</p>'
            f'<p class="rsum">{esc(usage_line(c, as_of))}</p>'
            f'<ul>{"".join(items)}</ul><p class="note">{esc(c["voices_note"])}</p></section>')


PAGES.update(LOCALES)

# 2026-11-15: section headlines match the store screenshots (#218), and the
# closing line moves to the top. (s1, s3, s4 title, s4 body) per language.
SECTION_COPY = {
    "en": [
        "Your favorite part, on repeat",
        "Chorus after chorus",
        "Sounds from your videos",
        "Open a video from your photo library or the Files app, and the app takes just the sound. A trip video, or the voices of family and pets, can be your alarm too."
    ],
    "ja": [
        "好きな部分がくり返し鳴る",
        "好きなサビがつぎつぎに",
        "動画の音もアラームに",
        "写真ライブラリやファイルアプリの動画を開くと、音だけを取り出してアラームにできます。旅行の動画や、家族・ペットの声も使えます。"
    ],
    "fr": [
        "Ton passage préféré, en boucle",
        "Refrain après refrain",
        "Le son de tes vidéos",
        "Ouvre une vidéo de ta photothèque ou de l’app Fichiers : l’app n’en garde que le son. Une vidéo de voyage, la voix de tes proches ou de ton animal peuvent aussi devenir ton réveil."
    ],
    "de": [
        "Dein Lieblingsteil, in Dauerschleife",
        "Refrain für Refrain",
        "Der Ton aus deinen Videos",
        "Öffne ein Video aus deiner Mediathek oder der Dateien-App, und die App übernimmt nur den Ton. Auch ein Reisevideo oder die Stimmen von Familie und Haustier werden so zum Wecker."
    ],
    "es": [
        "Tu parte favorita, en bucle",
        "Estribillo tras estribillo",
        "El sonido de tus vídeos",
        "Abre un vídeo de tu fototeca o de la app Archivos y la app se queda solo con el sonido. Un vídeo de un viaje o la voz de tu familia o tu mascota también pueden ser tu alarma."
    ],
    "pt-BR": [
        "Seu trecho favorito, em repetição",
        "Refrão atrás de refrão",
        "O som dos seus vídeos",
        "Abra um vídeo da Fototeca ou do app Arquivos e o app usa só o som. Um vídeo de viagem ou a voz da família e do seu pet também podem virar seu despertador."
    ],
    "it": [
        "La tua parte preferita, a ripetizione",
        "Un ritornello dopo l’altro",
        "L’audio dei tuoi video",
        "Apri un video dalla libreria foto o dall’app File e l’app ne prende solo l’audio. Anche un video di viaggio o la voce della famiglia o del tuo animale possono diventare la sveglia."
    ],
    "nl": [
        "Je favoriete stuk, steeds opnieuw",
        "Refrein na refrein",
        "Het geluid van je video’s",
        "Open een video uit je fotobibliotheek of de Bestanden-app en de app neemt alleen het geluid. Ook een reisvideo of de stem van je familie of huisdier kan je wekker worden."
    ],
    "ko": [
        "좋아하는 부분이 반복해서 울려요",
        "좋아하는 후렴이 차례로",
        "동영상 소리도 알람으로",
        "사진 보관함이나 파일 앱의 동영상을 열면 소리만 꺼내 알람으로 쓸 수 있어요. 여행 동영상이나 가족·반려동물의 목소리도 쓸 수 있습니다."
    ],
    "zh-Hans": [
        "最爱的片段，循环响起",
        "最爱的副歌，一首接一首",
        "视频里的声音也能当闹钟",
        "打开照片图库或“文件”App 里的视频，App 只取出其中的声音做成闹钟。旅行视频、家人或宠物的声音也可以。"
    ],
    "pl": [
        "Ulubiony fragment w pętli",
        "Refren za refrenem",
        "Dźwięk z twoich filmów",
        "Otwórz film z biblioteki zdjęć lub aplikacji Pliki, a aplikacja weźmie z niego tylko dźwięk. Film z podróży albo głos rodziny czy zwierzaka też może być budzikiem."
    ],
    "cs": [
        "Oblíbená část pořád dokola",
        "Refrén za refrénem",
        "Zvuk z tvých videí",
        "Otevři video z knihovny fotek nebo z aplikace Soubory a aplikace z něj vezme jen zvuk. Budíkem může být i video z cesty nebo hlas rodiny či mazlíčka."
    ],
    "ar": [
        "جزؤك المفضل يتكرر",
        "لازمة تلو الأخرى",
        "الصوت من مقاطع الفيديو",
        "افتح فيديو من مكتبة الصور أو تطبيق الملفات، فيأخذ التطبيق الصوت فقط. يمكن أن يصبح فيديو من رحلة أو صوت عائلتك أو حيوانك الأليف منبهك أيضًا."
    ]
}
# The top headline. Japanese keeps 「曲」 for search; other languages reuse their closing line.
TOP_TITLE = {"ja": "明日の朝は、好きな曲のサビで起きる"}
for _lang, _c in PAGES.items():
    _s1, _s3, _s4t, _s4b = SECTION_COPY[_lang]
    _c.update(s1_title=_s1, s3_title=_s3, s4_title=_s4t, s4_body=_s4b)
    _c["closing_title"] = _c["hero_title"]
    _c["hero_title"] = TOP_TITLE.get(_lang, _c["end_title"].rstrip("。.!"))
for _c in PAGES.values():
    _c.setdefault("dir", "ltr")

CSS = """
:root{color-scheme:light;--text:#1C1714;--muted:#5E5650;--line:#E7E2DD;--accent:#FF843B;--ink:#4A1A6B;--wave:#D6D1CC}
/* App colors: orange (AccentColor) is for graphics only — 2.4:1 on white is too low for text; text accents use the icon's purple. */
*{box-sizing:border-box}html{-webkit-text-size-adjust:100%}
body{margin:0;background:#fff;color:var(--text);font:18px/1.7 -apple-system,BlinkMacSystemFont,"Hiragino Sans","Noto Sans JP",sans-serif}
a{color:var(--ink);text-underline-offset:3px}
.wrap{max-width:720px;margin:0 auto;padding:0 20px}
header{display:flex;justify-content:space-between;align-items:center;padding:18px 0 8px;font-size:16px}
.brand{display:flex;align-items:center;gap:10px;font-weight:600;text-decoration:none;color:var(--text)}
.brand img{width:32px;height:32px;border-radius:8px}
h1,h2,h3{word-break:auto-phrase;text-wrap:balance}
.ph{display:inline-block}
p,li{word-break:auto-phrase}
:lang(ko) h1,:lang(ko) h2,:lang(ko) h3,:lang(ko) p{word-break:keep-all}
h1{font-size:clamp(32px,6.4vw,48px);line-height:1.2;letter-spacing:-.015em;margin:36px 0 14px}
.lead{font-size:20px;color:var(--muted);margin:0 0 24px;max-width:34em}
.badge img{height:52px;width:auto;display:block}
.req{font-size:15px;color:var(--muted);margin:10px 0 0}
.hstats{font-size:15px;color:var(--muted);margin:10px 0 0}
figure{margin:44px 0 8px}
.wavebox{position:relative;padding-bottom:26px;direction:ltr}
.wave{display:block;width:100%;height:auto}
.wavelabel{position:absolute;bottom:0;transform:translateX(-50%);white-space:nowrap;font-size:14px;font-weight:600;color:var(--ink)}
figcaption{font-size:16px;color:var(--muted);margin-top:8px}
h2{font-size:26px;line-height:1.35;margin:56px 0 10px}
.shot{display:block;width:100%;max-width:340px;height:auto;border:1px solid var(--line);border-radius:22px;margin:18px 0 0}
.side{float:inline-end;width:132px;height:auto;margin-block:0 12px;margin-inline:20px 0}
.clear{clear:both}
@media (max-width:520px){.side{float:none;display:block;width:180px;margin:4px auto 12px}}
h3{font-size:19px;line-height:1.4;margin:30px 0 6px}
.faq p{margin:0;color:var(--muted)}
.hero{display:flex;gap:32px;align-items:center}
.hero>div{flex:1;min-width:0}
.hero-art{width:240px;height:auto;flex:none}
@media (max-width:560px){.hero{flex-direction:column;align-items:stretch;gap:20px}.hero-art{width:230px;align-self:center}}
.end{margin:64px 0 0;padding-top:32px;border-top:1px solid var(--line);display:flex;gap:28px;align-items:center}
.end h2{margin:0 0 18px}
.end-art{width:180px;height:auto;flex:none}
@media (max-width:560px){.end{flex-direction:column;align-items:flex-start}.end-art{width:220px}}
.voices ul{list-style:none;margin:18px 0 0;padding:0}
.voices li{padding:16px 0;border-top:1px solid var(--line)}
.stars{color:var(--accent);letter-spacing:.08em;margin-right:10px}
.rmeta{font-size:15px;color:var(--muted)}
.voices p{margin:6px 0 0}
.voices .tr{color:var(--muted);font-size:16px}
.fixed{font-size:13px;color:var(--muted);margin-top:8px}
.rsum{margin:8px 0 0;color:var(--muted);font-size:15px}
.rating{display:flex;gap:28px;align-items:center;margin:16px 0 0}
.score{text-align:center;flex:none}
.big{font-size:56px;font-weight:700;line-height:1;letter-spacing:-.02em}
.bigstars{color:var(--accent);letter-spacing:.1em;margin-top:6px}
.bars{flex:1;max-width:360px}
.bar{display:flex;align-items:center;gap:10px;font-size:13px;line-height:1.6}
.bl{width:5.5em;text-align:end;color:var(--muted);letter-spacing:.02em;font-size:11px}
.bt{flex:1;height:6px;background:var(--line);border-radius:3px;overflow:hidden}
.bf{display:block;height:100%;background:var(--accent);border-radius:3px}
.bn{width:2em;color:var(--muted);text-align:end}
.note{font-size:14px;color:var(--muted);margin-top:12px}
.langs{margin:40px 0 0;padding-top:20px;border-top:1px solid var(--line);display:flex;flex-wrap:wrap;gap:6px 16px;font-size:15px}
.langs a[aria-current]{color:var(--text);text-decoration:none;font-weight:600}
.doc h1{font-size:34px;margin-top:28px}
.perms{padding-inline-start:1.2em}
.perms li{margin:6px 0}
.featured{margin:44px 0 0;padding:20px 22px;border-inline-start:4px solid var(--accent);background:#FFF8F2;border-radius:0 12px 12px 0}
[dir=rtl] .featured{border-radius:12px 0 0 12px}
.featured blockquote{margin:0}
.featured .orig{font-size:17px;line-height:1.7;margin:0}
.featured .tr{color:var(--muted);font-size:16px;margin:10px 0 0}
.featured figcaption{margin-top:12px}
footer{padding:28px 0 56px;font-size:15px;display:flex;gap:8px 20px;flex-wrap:wrap}
.made{color:var(--muted);flex-basis:100%}
"""


HOWTO_CSS = """
.howto .intro p{margin:0 0 14px}
.howto h2{font-size:22px;margin:48px 0 10px}
.howto section p{margin:0 0 12px}
.howto .steps{margin:12px 0 0;padding-inline-start:1.4em}
.howto .steps li{margin:6px 0;padding-inline-start:.2em}
.howto .steps li::marker{color:var(--muted);font-variant-numeric:tabular-nums}
.howto .notes{margin:14px 0 0;padding-inline-start:1.2em;font-size:16px;color:var(--muted)}
.howto .notes li{margin:4px 0}
.howto .shot{margin:16px 0 4px}
.howto .cta{margin:24px 0 0}
.howto .tablewrap{overflow-x:auto;margin-top:12px}
.howto .compare{width:100%;table-layout:fixed;border-collapse:collapse;font-size:15px;line-height:1.5}
.howto .compare th,.howto .compare td{border-bottom:1px solid var(--line);padding:9px 10px 9px 0;text-align:start;vertical-align:top;word-break:auto-phrase;overflow-wrap:anywhere}
.howto .compare thead th{font-weight:600;border-bottom-color:var(--text)}
.howto .compare tbody th{font-weight:400;color:var(--muted);width:22%}
@media(max-width:560px){.howto .compare{font-size:13px}.howto .compare th,.howto .compare td{padding-inline-end:6px}}
"""


def esc(s):
    return html.escape(s, quote=True)


def phrases(s):
    """Keep each comma-separated phrase on one line where it fits (Japanese headings)."""
    parts = s.split("、")
    return "".join(f'<span class="ph">{esc(p)}{"、" if i < len(parts) - 1 else ""}</span>' for i, p in enumerate(parts))


# Apple's official localized badges (Marketing Toolbox), saved unaltered in assets/img/badges/
BADGE_FILE = {"en": "en-us", "ja": "ja-jp", "fr": "fr-fr", "de": "de-de", "es": "es-es", "pt-BR": "pt-br",
              "it": "it-it", "nl": "nl-nl", "ko": "ko-kr", "zh-Hans": "zh-cn", "pl": "pl-pl", "cs": "cs-cz",
              "ar": "ar-sa"}


def badge_width(name, height=52):
    """Badges differ in width per language; keep Apple's aspect ratio."""
    with open(os.path.join(ROOT, "assets", "img", "badges", f"{name}.svg"), encoding="utf-8") as f:
        w, h = re.search(r'viewBox="0 0 ([\d.]+) ([\d.]+)"', f.read()).groups()
    return round(height * float(w) / float(h))


def badge(c, img, position):
    name = BADGE_FILE[c["html_lang"]]
    return (f'<a class="badge" href="{APP_STORE_URL}" data-pos="{position}" rel="noopener">'
            f'<img src="{img}badges/{name}.svg" alt="{esc(c["badge_alt"])}" width="{badge_width(name)}" height="52"></a>')


def waveform_svg(c):
    """The page's one signature element: a song as a waveform, with the chorus lit."""
    import math
    n, w, h = 96, 720, 120
    gap = w / n
    lo, hi = 52, 70
    bars = []
    for i in range(n):
        t = i / n
        amp = 0.28 + 0.22 * math.sin(t * 9.1) ** 2 + 0.18 * abs(math.sin(t * 37.3)) + 0.12 * math.sin(t * 3.2 + 1) ** 2
        if lo <= i < hi:
            amp = min(0.98, amp + 0.25)
        bh = max(6, amp * (h - 36))
        x = i * gap + gap * 0.18
        y = (h - 30 - bh) / 2
        color = "var(--accent)" if lo <= i < hi else "var(--wave)"
        bars.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{gap * 0.64:.1f}" height="{bh:.1f}" rx="{gap * 0.32:.1f}" fill="{color}"/>')
    x0, x1 = lo * gap, hi * gap
    line = f'<line x1="{x0:.1f}" y1="{h - 22}" x2="{x1:.1f}" y2="{h - 22}" stroke="var(--ink)" stroke-width="2"/>'
    svg = (f'<svg class="wave" viewBox="0 0 {w} {h - 18}" role="img" aria-label="{esc(c["wave_caption"])}">'
           + "".join(bars) + line + "</svg>")
    # The label is HTML, not SVG text, so it doesn't shrink with the waveform on phones.
    mid = (x0 + x1) / 2 / w * 100
    return f'<div class="wavebox">{svg}<span class="wavelabel" style="left:{mid:.1f}%">{esc(c["wave_label"])}</span></div>'


def jsonld(lang, c):
    url = BASE + c["path"]
    app = {
        "@context": "https://schema.org",
        "@type": "SoftwareApplication",
        "name": "My Sound Alarm",
        "alternateName": "CustomSoundAlarm",
        "operatingSystem": "iOS 26.0 or later",
        "applicationCategory": "UtilitiesApplication",
        "description": c["meta"],
        "url": url,
        "downloadUrl": APP_STORE_URL,
        "sameAs": APP_STORE_URL,
        "image": BASE + "assets/img/icon.png",
        "screenshot": BASE + ("assets/img/crop-ja.jpg" if lang == "ja" else "assets/img/crop-en.jpg"),
        "author": {"@type": "Person", "name": "tkys", "url": "https://github.com/tkys"},
    }
    faq = {
        "@context": "https://schema.org",
        "@type": "FAQPage",
        "inLanguage": c["html_lang"],
        "mainEntity": [
            {"@type": "Question", "name": q,
             "acceptedAnswer": {"@type": "Answer", "text": a}}
            for q, a in c["faq"]
        ],
    }
    return "\n".join(
        f'<script type="application/ld+json">{json.dumps(o, ensure_ascii=False)}</script>'
        for o in (app, faq)
    )


def analytics(lang):
    if not POSTHOG_KEY:
        return ""
    # Cookieless: in-memory persistence, no session recording, so no consent banner is needed.
    # Only on the published site, so local/LAN previews never reach PostHog.
    return f"""<script>
// Owner opt-out: open the page once with ?internal=1 on each of your devices (?internal=0 to undo).
var csaInternal=false;try{{var q=new URLSearchParams(location.search).get("internal");if(q==="1")localStorage.setItem("csa_internal","1");if(q==="0")localStorage.removeItem("csa_internal");csaInternal=localStorage.getItem("csa_internal")==="1";}}catch(e){{}}
if(location.hostname==="mysoundalarm.com"&&!csaInternal){{
!function(t,e){{var o,n,p,r;e.__SV||(window.posthog=e,e._i=[],e.init=function(i,s,a){{function g(t,e){{var o=e.split(".");2==o.length&&(t=t[o[0]],e=o[1]),t[e]=function(){{t.push([e].concat(Array.prototype.slice.call(arguments,0)))}}}}(p=t.createElement("script")).type="text/javascript",p.crossOrigin="anonymous",p.async=!0,p.src=s.api_host.replace(".i.posthog.com","-assets.i.posthog.com")+"/static/array.js",(r=t.getElementsByTagName("script")[0]).parentNode.insertBefore(p,r);var u=e;for(void 0!==a?u=e[a]=[]:a="posthog",u.people=u.people||[],u.toString=function(t){{var e="posthog";return"posthog"!==a&&(e+="."+a),t||(e+=" (stub)"),e}},u.people.toString=function(){{return u.toString(1)+".people (stub)"}},o="init capture register register_once unregister opt_out_capturing has_opted_out_capturing opt_in_capturing reset".split(" "),n=0;n<o.length;n++)g(u,o[n]);e._i.push([i,s,a])}},e.__SV=1)}}(document,window.posthog||[]);
posthog.init("{POSTHOG_KEY}",{{api_host:"{POSTHOG_HOST}",persistence:"memory",person_profiles:"identified_only",disable_session_recording:true,capture_pageview:true}});
posthog.register({{site_lang:"{lang}"}});
document.addEventListener("click",function(e){{var a=e.target.closest("a.badge");if(a)posthog.capture("app_store_link_clicked",{{position:a.dataset.pos||""}});}});
}}
</script>"""


def redirect_script(suffix="", langs=None):
    """On the English root only: send first-time visitors to their browser language.

    - Only when someone lands on the root directly. A ?lang=… link from our own language
      list, or arriving from another page of this site, keeps them where they chose.
    - Nothing is stored on the device. Crawlers read each language page directly (hreflang).
    - Relative paths, so local previews stay local; query/hash are kept (?internal=1 etc.).
    - langs: restrict targets to languages that have this page (e.g. howto.html).
    """
    allowed = set(langs) if langs is not None else None
    targets = {
        o["html_lang"].split("-")[0].lower(): o["path"]
        for l, o in PAGES.items()
        if o["path"] and o["html_lang"] != "zh-Hans" and (allowed is None or l in allowed)
    }
    zh_branch = "" if allowed is not None else (
        'if(t.indexOf("zh")===0){if(t==="zh-cn"||t==="zh-sg"'
        '||t.indexOf("zh-hans")===0){location.replace("zh-hans/"+sfx+location.search+location.hash);}return;}'
    )
    return """<script>
(function(){try{
var q=new URLSearchParams(location.search);if(q.has("lang"))return;
if(document.referrer&&new URL(document.referrer).pathname.indexOf(location.pathname)===0&&new URL(document.referrer).host===location.host)return;
var map=%s,sfx=%s,ls=navigator.languages||[navigator.language];
for(var i=0;i<ls.length;i++){var t=(ls[i]||"").toLowerCase();
if(t.indexOf("en")===0)return;
%s
var k=t.split("-")[0];if(map[k]){location.replace(map[k]+sfx+location.search+location.hash);return;}}
}catch(e){}})();
</script>""" % (json.dumps(targets), json.dumps(suffix), zh_branch)


def page(lang, c, ratings):
    prefix = "../" if c["path"] else ""
    howto_link = (
        f'<p style="margin:12px 0 0"><a href="howto.html">'
        f'{esc(HOWTO[lang]["top_link"])} →</a></p>'
        if lang in HOWTO else ""
    )
    # Language list in the footer; the root link carries ?lang so the redirect below leaves it alone
    langs = " ".join(
        f'<a href="{BASE + o["path"]}{"?lang=en" if not o["path"] else ""}" hreflang="{o["html_lang"]}" lang="{o["html_lang"]}"'
        f'{" aria-current=page" if l == lang else ""}>{esc(o["lang_name"])}</a>'
        for l, o in PAGES.items()
    )
    shot = "crop-ja.jpg" if lang == "ja" else "crop-en.jpg"  # the app UI is English outside Japanese
    img = f"{prefix}assets/img/"
    alts = "\n".join(
        f'<link rel="alternate" hreflang="{PAGES[l]["html_lang"]}" href="{BASE + PAGES[l]["path"]}">'
        for l in PAGES
    ) + f'\n<link rel="alternate" hreflang="x-default" href="{BASE}">'
    faqs = []
    for q, a in c["faq"]:
        faqs.append(f"<h3>{esc(q)}</h3><p>{esc(a)}</p>")
    return f"""<!doctype html>
<html lang="{c["html_lang"]}" dir="{c["dir"]}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light">
<title>{esc(c["title"])}</title>
<meta name="description" content="{esc(c["meta"])}">
<link rel="canonical" href="{BASE + c["path"]}">
{alts}
<meta property="og:title" content="{esc(c["title"])}">
<meta property="og:description" content="{esc(c["meta"])}">
<meta property="og:image" content="{BASE}assets/img/hero.jpg">
<meta property="og:type" content="website">
<meta property="og:url" content="{BASE + c["path"]}">
<meta property="og:site_name" content="My Sound Alarm">
<meta property="og:locale" content="{c["og_locale"]}">
{redirect_script() if lang == "en" else ""}
<meta name="twitter:card" content="summary_large_image">
<link rel="apple-touch-icon" href="{img}icon.png">
<meta name="apple-itunes-app" content="app-id={APP_ID}">
<link rel="icon" href="{img}icon.png">
<style>{CSS}</style>
{jsonld(lang, c)}
</head>
<body>
<div class="wrap">
<header><a class="brand" href="{BASE + c["path"]}"><img src="{img}icon.png" alt="">My Sound Alarm</a>
<a href="#languages">{esc(c["lang_name"])} ▾</a></header>
<main>
<section class="hero"><div>
<h1>{phrases(c["hero_title"])}</h1>
<p class="lead">{esc(c["hero_body"])}</p>
{badge(c, img, "hero")}
{hero_stats_html(c, ratings)}
<p class="req">{esc(c["req"])}</p>{howto_link}
</div><img class="hero-art" src="{img}hero.jpg" alt="" width="420" height="560"></section>
<figure>{waveform_svg(c)}<figcaption>{esc(c["wave_caption"])}</figcaption></figure>
{featured_html(lang, c)}
<h2>{esc(c["s1_title"])}</h2>
<p>{esc(c["s1_body"])}</p>
<img class="shot" src="{img}{shot}" alt="{esc(c["s1_img_alt"])}" width="340" height="383">
<h2>{esc(c["s2_title"])}</h2>
<img class="side" src="{img}silent.jpg" alt="" width="132" height="132" loading="lazy">
<p>{esc(c["s2_body"])}</p>
<div class="clear"></div>
<h2>{esc(c["s3_title"])}</h2>
<img class="side" src="{img}playlist.jpg" alt="" width="132" height="132" loading="lazy">
<p>{esc(c["s3_body"])}</p>
<div class="clear"></div>
<h2>{esc(c["s4_title"])}</h2>
<img class="side" src="{img}video.jpg" alt="" width="132" height="132" loading="lazy">
<p>{esc(c["s4_body"])}</p>
<div class="clear"></div>
{reviews_html(lang, c, ratings)}
<section class="faq"><h2>{esc(c["faq_title"])}</h2>{"".join(faqs)}</section>
<section class="end"><div><h2>{phrases(c["closing_title"])}</h2>{badge(c, img, "bottom")}</div></section>
</main>
<nav id="languages" class="langs" aria-label="Language">{langs}</nav>
<footer><span class="made">{esc(c["made_by"])}</span><a href="support.html">{esc(c["footer_support"])}</a><a href="privacy.html">{esc(c["footer_privacy"])}</a></footer>
</div>
{analytics(lang)}
</body>
</html>
"""


def doc_page(lang, c, kind):
    """support.html / privacy.html in the page's language (same look as the landing page)."""
    prefix = "../" if c["path"] else ""
    img = f"{prefix}assets/img/"
    key = c["html_lang"]
    mail = f'<a href="mailto:{EMAIL}">{EMAIL}</a>'
    if kind == "support":
        d = SUPPORT[key]
        title = d["title"]
        faqs = "".join(
            f"<h3>{esc(q)}</h3><p>{esc(a)}</p>"
            for q, a in d["faq"]
        )
        howto_link = (
            f'<p style="margin:12px 0 0"><a href="howto.html">'
            f'{esc(HOWTO[lang]["support_link"])} →</a></p>'
            if lang in HOWTO else ""
        )
        body = (
            f'<div style="margin:18px 0 8px">{badge(c, img, "support_top")}</div>'
            f'<p class="lead">{esc(d["intro"]).replace("{email}", mail)}</p>'
            + howto_link
            + faqs
            + f'<div style="margin:36px 0 8px">'
              f'{badge(c, img, "support_bottom")}</div>'
            + f'<p class="req">{esc(d["req"])}</p>'
        )
    else:
        d = PRIVACY[key]
        title = d["title"]
        perms = "".join(f"<li><b>{esc(n)}</b> — {esc(t)}</li>" for n, t in d["perms"])
        body = (f'<p class="req">{esc(d["updated"].format(date=UPDATED))}</p>'
                + (f'<p class="note">{esc(d["note"])}</p>' if d["note"] else "")
                + "".join(f"<p>{esc(p)}</p>" for p in d["paras"][:3])
                + f'<p>{esc(d["perms_intro"])}</p><ul class="perms">{perms}</ul>'
                + "".join(f"<p>{esc(p)}</p>" for p in d["paras"][3:])
                + f'<p>{esc(d["contact"]).replace("{email}", mail)}</p>')
    langs = " ".join(
        f'<a href="{BASE + o["path"]}{kind}.html{"?lang=en" if not o["path"] else ""}" hreflang="{o["html_lang"]}" lang="{o["html_lang"]}"'
        f'{" aria-current=page" if l == lang else ""}>{esc(o["lang_name"])}</a>'
        for l, o in PAGES.items()
    )
    alts = "\n".join(
        f'<link rel="alternate" hreflang="{PAGES[l]["html_lang"]}" href="{BASE + PAGES[l]["path"]}{kind}.html">'
        for l in PAGES
    ) + f'\n<link rel="alternate" hreflang="x-default" href="{BASE}{kind}.html">'
    return f"""<!doctype html>
<html lang="{c["html_lang"]}" dir="{c["dir"]}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light">
<title>{esc(title)} – My Sound Alarm</title>
<link rel="canonical" href="{BASE + c["path"]}{kind}.html">
{alts}
{redirect_script(kind + ".html") if lang == "en" else ""}
<link rel="icon" href="{img}icon.png">
<style>{CSS}</style>
</head>
<body>
<div class="wrap">
<header><a class="brand" href="{BASE + c["path"]}"><img src="{img}icon.png" alt="">My Sound Alarm</a>
<a href="#languages">{esc(c["lang_name"])} ▾</a></header>
<main class="doc">
<h1>{esc(title)}</h1>
{body}
</main>
<nav id="languages" class="langs" aria-label="Language">{langs}</nav>
<footer><span class="made">{esc(c["made_by"])}</span><a href="{BASE + c["path"]}">My Sound Alarm</a><a href="support.html">{esc(c["footer_support"])}</a><a href="privacy.html">{esc(c["footer_privacy"])}</a></footer>
</div>
{analytics(lang)}
</body>
</html>
"""


def howto_page(lang, c):
    """Comparison page: Clock app vs GarageBand vs My Sound Alarm (#190)."""
    d = HOWTO[lang]
    prefix = "../" if c["path"] else ""
    img = f"{prefix}assets/img/"
    def section(s):
        paras = "".join(f"<p>{esc(p)}</p>" for p in s.get("paras", []))
        shot = (
            f'<img class="shot" src="{img}{d["shot"]}" alt="{esc(d["shot_alt"])}" width="340" height="383">'
            if s.get("app") else ""
        )
        steps = "".join(f"<li>{esc(step)}</li>" for step in s["steps"])
        notes = "".join(f"<li>{esc(n)}</li>" for n in s.get("notes", []))
        cta = f'<div class="cta">{badge(c, img, "howto_top")}</div>' if s.get("app") else ""
        return (
            f'<section><h2>{esc(s["h2"])}</h2>{paras}{shot}'
            f'<ol class="steps">{steps}</ol>'
            f'{f"<ul class=notes>{notes}</ul>" if notes else ""}{cta}</section>'
        )

    intro = "".join(f"<p>{esc(p)}</p>" for p in d["intro"])
    sections = "".join(section(s) for s in d["sections"])
    head = "".join(f"<th>{esc(h)}</th>" for h in d["table_head"])
    rows = "".join(
        "<tr>"
        + "".join(
            f"<th>{esc(cell)}</th>" if index == 0 else f"<td>{esc(cell)}</td>"
            for index, cell in enumerate(row)
        )
        + "</tr>"
        for row in d["table_rows"]
    )
    # 比較表は導入のすぐ下に置く（#345）。表の直後に App Store のボタンを1つ出す。
    compare = (
        f'<section><h2>{esc(d["table_title"])}</h2>'
        f'<div class="tablewrap"><table class="compare"><thead><tr>{head}</tr></thead>'
        f'<tbody>{rows}</tbody></table></div>'
        f'<div class="cta">{badge(c, img, "howto_compare")}</div></section>'
    )
    howto_langs = [l for l in PAGES if l in HOWTO]
    langs = " ".join(
        f'<a href="{BASE + PAGES[o]["path"]}howto.html{"?lang=en" if not PAGES[o]["path"] else ""}"'
        f' hreflang="{PAGES[o]["html_lang"]}" lang="{PAGES[o]["html_lang"]}"'
        f'{" aria-current=page" if o == lang else ""}>{esc(PAGES[o]["lang_name"])}</a>'
        for o in howto_langs
    )
    alts = "\n".join(
        f'<link rel="alternate" hreflang="{PAGES[o]["html_lang"]}" href="{BASE + PAGES[o]["path"]}howto.html">'
        for o in howto_langs
    ) + f'\n<link rel="alternate" hreflang="x-default" href="{BASE}howto.html">'
    return f"""<!doctype html>
<html lang="{c["html_lang"]}" dir="{c["dir"]}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light">
<title>{esc(d["title"])} – My Sound Alarm</title>
<meta name="description" content="{esc(d["meta"])}">
<link rel="canonical" href="{BASE + c["path"]}howto.html">
{alts}
<meta property="og:title" content="{esc(d["title"])}">
<meta property="og:description" content="{esc(d["meta"])}">
<meta property="og:type" content="article">
<meta property="og:url" content="{BASE + c["path"]}howto.html">
<meta property="og:site_name" content="My Sound Alarm">
{redirect_script("howto.html", HOWTO.keys()) if lang == "en" else ""}
<link rel="icon" href="{img}icon.png">
<style>{CSS}{HOWTO_CSS}</style>
</head>
<body>
<div class="wrap">
<header><a class="brand" href="{BASE + c["path"]}"><img src="{img}icon.png" alt="">My Sound Alarm</a>
<a href="#languages">{esc(c["lang_name"])} ▾</a></header>
<main class="doc howto">
<h1>{esc(d["h1"])}</h1>
<div class="intro">{intro}</div>
{compare}
{sections}
<div class="cta">{badge(c, img, "howto_bottom")}</div>
</main>
<nav id="languages" class="langs" aria-label="Language">{langs}</nav>
<footer><span class="made">{esc(c["made_by"])}</span><a href="{BASE + c["path"]}">My Sound Alarm</a><a href="support.html">{esc(c["footer_support"])}</a><a href="privacy.html">{esc(c["footer_privacy"])}</a></footer>
</div>
{analytics(lang)}
</body>
</html>
"""


def sitemap():
    urls = []
    for page_file in ("", "support.html", "privacy.html"):
        for l, c in PAGES.items():
            alts = "".join(
                f'<xhtml:link rel="alternate" hreflang="{PAGES[o]["html_lang"]}" href="{BASE + PAGES[o]["path"] + page_file}"/>'
                for o in PAGES
            )
            urls.append(f"<url><loc>{BASE + c['path'] + page_file}</loc>{alts}</url>")
    howto_langs = [l for l in PAGES if l in HOWTO]
    for l in howto_langs:
        c = PAGES[l]
        alts = "".join(
            f'<xhtml:link rel="alternate" hreflang="{PAGES[o]["html_lang"]}" href="{BASE + PAGES[o]["path"]}howto.html"/>'
            for o in howto_langs
        ) + f'<xhtml:link rel="alternate" hreflang="x-default" href="{BASE}howto.html"/>'
        urls.append(f"<url><loc>{BASE + c['path']}howto.html</loc>{alts}</url>")
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
            'xmlns:xhtml="http://www.w3.org/1999/xhtml">\n' + "\n".join(urls) + "\n</urlset>\n")


BANNED = ["free", "無料", "必ず", "絶対", "確実", "guarantee",
          "gratuit", "kostenlos", "gratis", "gratuito", "gratuita", "gratuitamente",
          "무료", "免费", "darmow", "za darmo", "zdarma", "bezplat", "مجان",
          "toujours garanti", "garantiert", "garantizado", "garantido", "garantito", "gegarandeerd",
          "보장", "保证", "gwarantowan", "zaručen", "مضمون"]


def main():
    ratings = fetch_ratings()
    print("ratings:", ratings)
    quoted = json.dumps([[v["title"], v["body"], v["tr"]] for v in REVIEWS], ensure_ascii=False).lower()
    assert not [w for w in BANNED if w in quoted], "banned word in quoted reviews"
    docs = json.dumps([SUPPORT, PRIVACY, HOWTO], ensure_ascii=False).lower()
    assert not [w for w in BANNED if w in docs], [w for w in BANNED if w in docs]
    for lang, c in PAGES.items():
        text = json.dumps(c, ensure_ascii=False).lower()
        bad = [w for w in BANNED if w in text]
        assert not bad, f"{lang}: banned words {bad}"
        out = os.path.join(ROOT, c["path"], "index.html")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        with open(out, "w", encoding="utf-8") as f:
            f.write(page(lang, c, ratings))
        for kind in ("support", "privacy"):
            with open(os.path.join(ROOT, c["path"], f"{kind}.html"), "w", encoding="utf-8") as f:
                f.write(doc_page(lang, c, kind))
        if lang in HOWTO:
            with open(os.path.join(ROOT, c["path"], "howto.html"), "w", encoding="utf-8") as f:
                f.write(howto_page(lang, c))
        print("wrote", os.path.relpath(out, ROOT))
    with open(os.path.join(ROOT, "sitemap.xml"), "w", encoding="utf-8") as f:
        f.write(sitemap())
    print("wrote sitemap.xml")


if __name__ == "__main__":
    main()
