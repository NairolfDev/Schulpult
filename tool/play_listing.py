"""Push the Play store listing (texts, icon, feature graphic, phone and watch screenshots).

Used by .github/workflows/play-listing.yml. Needs PLAY_SERVICE_ACCOUNT_JSON.
Texts: distribution/play/listings/<lang>/{title,short,full}.txt
Images: distribution/play/{icon-512,feature-graphic}.png,
        docs/screenshots/store/<de|en>-*.png
"""
import glob
import json
import os
import sys

PACKAGE = 'dev.nairolf.schulpult'
LANGS = {'de-DE': 'de', 'en-US': 'en'}


def read(lang, name):
    with open(f'distribution/play/listings/{lang}/{name}.txt', encoding='utf-8') as f:
        return f.read().strip()


def check(lang):
    limits = {'title': 30, 'short': 80, 'full': 4000}
    for name, limit in limits.items():
        n = len(read(lang, name))
        assert 0 < n <= limit, f'{lang}/{name}.txt has {n} characters (limit {limit})'


def main():
    for lang in LANGS:
        check(lang)
    if '--check' in sys.argv:
        print('listing texts ok')
        return

    from google.oauth2 import service_account
    from googleapiclient.discovery import build
    from googleapiclient.http import MediaFileUpload

    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ['PLAY_SERVICE_ACCOUNT_JSON']),
        scopes=['https://www.googleapis.com/auth/androidpublisher'])
    edits = build('androidpublisher', 'v3', credentials=creds, cache_discovery=False).edits()
    edit = edits.insert(packageName=PACKAGE, body={}).execute()['id']
    kw = {'packageName': PACKAGE, 'editId': edit}

    for lang, short in LANGS.items():
        edits.listings().update(language=lang, body={
            'language': lang,
            'title': read(lang, 'title'),
            'shortDescription': read(lang, 'short'),
            'fullDescription': read(lang, 'full'),
        }, **kw).execute()
        images = {
            'icon': ['distribution/play/icon-512.png'],
            'featureGraphic': ['distribution/play/feature-graphic.png'],
            # `de-1-home.png` etc.; `de-wear-*` are the watch shots.
            'phoneScreenshots': sorted(glob.glob(f'docs/screenshots/store/{short}-[0-9]-*.png')),
            'wearScreenshots': sorted(glob.glob(f'docs/screenshots/store/{short}-wear-*.png')),
        }
        for kind, files in images.items():
            edits.images().deleteall(language=lang, imageType=kind, **kw).execute()
            for path in files:
                edits.images().upload(language=lang, imageType=kind,
                                      media_body=MediaFileUpload(path, mimetype='image/png'), **kw).execute()
            print(f'{lang}: {kind} x{len(files)}')

    # Play sends listing changes for review automatically (the parameter
    # changesNotSentForReview is refused). Unresolved: this commit still gets
    # a 403 although the texts and images upload fine; probably a missing
    # Play Console permission of the service account.
    edits.commit(**kw).execute()
    print('listing committed')


if __name__ == '__main__':
    main()
