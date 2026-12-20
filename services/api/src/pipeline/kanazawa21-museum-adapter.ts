// ADR-0018 facility source through the shared reviewed-facility adapter. Review: fixtures/kanazawa21-museum-smoking-places/PROVENANCE.md.
import type { ReleaseMetadata } from "./ingest.ts";
import { reviewedFacilityAdapter } from "./reviewed-facility-adapter.ts";

export const KANAZAWA21_MUSEUM_SOURCE_ID = "kanazawa21-museum-smoking-places";
export const KANAZAWA21_MUSEUM_PAGE_URL = "https://www.kanazawa21.jp/data_list.php?g=35&d=1";
export const KANAZAWA21_MUSEUM_FIXTURE_SHA256 = "5e51ca34698d860c8a3ab0d4a6fb8a100b43f45f73fc88b36b828f828c6064f2";
export const KANAZAWA21_MUSEUM_FIXTURE_RELEASE: ReleaseMetadata = {
  sourceUrl: KANAZAWA21_MUSEUM_PAGE_URL, observedOn: "2026-12-20", fetchedAt: "2026-12-20T10:12:21Z", httpLastModified: null,
};
export const KANAZAWA21_MUSEUM_ADAPTER = reviewedFacilityAdapter({
  sourceId: KANAZAWA21_MUSEUM_SOURCE_ID, slug: "kanazawa21-museum", displayName: "金沢21世紀美術館 喫煙コーナー（公式サイト）",
  pageUrl: KANAZAWA21_MUSEUM_PAGE_URL, fixtureFile: "kanazawa21-museum-page-facts.csv", fixtureSha256: KANAZAWA21_MUSEUM_FIXTURE_SHA256,
  release: KANAZAWA21_MUSEUM_FIXTURE_RELEASE,
  values: ["kanazawa21-museum", "金沢21世紀美術館 館外喫煙コーナー（広坂口付近）", "金沢21世紀美術館", "facility", "館外の広坂口付近（館内全面禁煙）", "石川県金沢市広坂1-2-1", "other", "https://www.kanazawa21.jp/data_list.php?g=35&d=1", "2026-12-20", "36.560334644", "136.657074317", "officialAddressGeocode", "abr-geocoder 2.3.1 abr-kanazawa-nonoichi-2026-10-26:sha256:7be5d250d29e1fb3befc00b5578b10406b4ba225ade172eb5b1148626a77014d residential_detail 入力=石川県金沢市広坂1-2-1 出力=石川県金沢市広坂1丁目2-1"],
  hostType: "other", environment: "unknown",
  attributionText: `出典：金沢21世紀美術館公式サイト ${KANAZAWA21_MUSEUM_PAGE_URL}（2026-12-20確認）。`
    + "位置の目安：アドレス・ベース・レジストリ（デジタル庁、公共データ利用規約1.0）をabr-geocoderで照合した所在地の代表点。"
    + "MannerPathが事実のみを正規化して作成。ピンは施設の代表点で喫煙場所そのものの位置ではありません。運営者・デジタル庁による推奨・保証を意味しません。",
  rightsBasis: { kind: "factReference", pageUrls: [KANAZAWA21_MUSEUM_PAGE_URL, "https://www.kanazawa21.jp/data_list.php?g=7&d=1"],
    termsUrls: [KANAZAWA21_MUSEUM_PAGE_URL, "https://www.kanazawa21.jp/data_list.php?g=60&d=1"],
    termsReading: "公式ページのフッターは「Copyright © 2024 21st Century Museum of Contemporary Art, Kanazawa. All right reserved.」。メニューの「サイトポリシー」(g=60)は個人情報の取扱いで、コンテンツの利用許諾でも制限でもない。転載・情報利用・DB化を明示的に禁止する条項は確認されず。ADR-0018 D-Rにより正規化事実（館内全面禁煙・館外の広坂口付近に喫煙コーナー・所在地）のみを参照し、文章・写真・地図・ロゴは複製しない。喫煙コーナーの正確な位置・時間・一般利用条件は記載がなく推測しない。オープンライセンスや運営者個別承認ではなく、異議・追加制限は保留・撤回審査。",
    prohibitsInformationUse: false, reviewedBy: "Claude source-review", reviewedOn: "2026-12-20" },
  reviewedBy: "Claude source-review", reviewedOn: "2026-12-20",
});
