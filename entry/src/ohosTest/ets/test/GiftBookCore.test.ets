import { describe, expect, it } from '@ohos/hypium';
import { GiftDirection, ReminderStatus, RepayStatus } from '../../../main/ets/constants/AppConstants';
import { Contact } from '../../../main/ets/model/Contact';
import { GiftBook } from '../../../main/ets/model/GiftBook';
import { GiftRecord } from '../../../main/ets/model/GiftRecord';
import { ReminderEvent } from '../../../main/ets/model/ReminderEvent';
import { BackupPayload } from '../../../main/ets/model/SettingsModel';
import { OverviewStats, WidgetSnapshot } from '../../../main/ets/model/StatisticsModel';
import { AnalyticsEngine } from '../../../main/ets/utils/AnalyticsEngine';
import { BackupCodec, CsvParseResult } from '../../../main/ets/utils/BackupCodec';
import { CryptoUtil } from '../../../main/ets/utils/CryptoUtil';
import { DateUtil, LunarInfo } from '../../../main/ets/utils/DateUtil';
import { FormatUtil } from '../../../main/ets/utils/FormatUtil';

export default function giftBookCoreTest(): void {
  describe('GiftBookCoreTests', () => {
    it('converts_solar_dates_to_accurate_chinese_lunar_dates', 0, () => {
      const cny2025: LunarInfo = DateUtil.solarToLunar('2025-01-29');
      expect(cny2025.shortText).assertEqual('正月初一');
      expect(cny2025.festival).assertEqual('春节');

      const cny2026: LunarInfo = DateUtil.solarToLunar('2026-02-17');
      expect(cny2026.shortText).assertEqual('正月初一');
      expect(cny2026.zodiac).assertEqual('马');

      const midAutumn2026: LunarInfo = DateUtil.solarToLunar('2026-09-25');
      expect(midAutumn2026.shortText).assertEqual('八月十五');
      expect(midAutumn2026.festival).assertEqual('中秋节');

      const leap2025Start: LunarInfo = DateUtil.solarToLunar('2025-07-25');
      expect(leap2025Start.shortText).assertEqual('闰六月初一');
      expect(leap2025Start.isLeap).assertTrue();

      const midAutumn2025: LunarInfo = DateUtil.solarToLunar('2025-10-06');
      expect(midAutumn2025.shortText).assertEqual('八月十五');
      expect(midAutumn2025.festival).assertEqual('中秋节');
      expect(midAutumn2025.isLeap).assertFalse();

      const end2025: LunarInfo = DateUtil.solarToLunar('2025-12-31');
      expect(end2025.shortText).assertEqual('冬月十二');

      const cny2027: LunarInfo = DateUtil.solarToLunar('2027-02-06');
      expect(cny2027.shortText).assertEqual('正月初一');
      expect(cny2027.festival).assertEqual('春节');

      const cny2030: LunarInfo = DateUtil.solarToLunar('2030-02-03');
      expect(cny2030.shortText).assertEqual('正月初一');
      expect(cny2030.festival).assertEqual('春节');
    });

    it('formats_amounts_and_chinese_capital_numerals', 0, () => {
      expect(FormatUtil.formatAmount(1200, false)).assertEqual('¥1,200');
      expect(FormatUtil.formatAmount(1200, true)).assertEqual('¥ ****');
      expect(FormatUtil.toChineseCapitalAmount(600)).assertEqual('陆佰元整');
      expect(FormatUtil.toChineseCapitalAmount(1288.5)).assertEqual('壹仟贰佰捌拾捌元伍角');
    });

    it('hashes_and_verifies_salted_pin_codes', 0, () => {
      const salt: string = 'demo_salt_01';
      const hash: string = CryptoUtil.hashPin('2580', salt);
      expect(hash.length).assertEqual(64);
      expect(CryptoUtil.verifyPin('2580', salt, hash)).assertTrue();
      expect(CryptoUtil.verifyPin('1234', salt, hash)).assertFalse();
    });

    it('roundtrips_json_backup_and_csv_records', 0, () => {
      const book: GiftBook = new GiftBook();
      book.id = 'b1';
      book.title = '婚礼答谢礼簿';
      book.category = '婚礼';
      book.eventDate = '2026-05-18';
      book.lunarDate = DateUtil.toLunarText(book.eventDate);

      const rec: GiftRecord = new GiftRecord();
      rec.id = 'r1';
      rec.direction = GiftDirection.RECEIVE;
      rec.bookId = 'b1';
      rec.contactId = 'c1';
      rec.contactName = '林致远';
      rec.relationGroup = '同事';
      rec.category = '婚礼';
      rec.amount = 1000;
      rec.eventDate = '2026-05-18';
      rec.lunarDate = DateUtil.toLunarText(rec.eventDate);
      rec.repayStatus = RepayStatus.PENDING;
      rec.note = '备注,含逗号"测试"';

      const payload: BackupPayload = new BackupPayload();
      payload.books = [book];
      payload.records = [rec];

      const jsonStr: string = BackupCodec.encodeBackupJson(payload);
      const decoded: BackupPayload = BackupCodec.decodeBackupJson(jsonStr);
      expect(decoded.books.length).assertEqual(1);
      expect(decoded.records.length).assertEqual(1);
      expect(decoded.records[0].amount).assertEqual(1000);

      const csvStr: string = BackupCodec.encodeRecordsToCsv([rec], [book]);
      const parsedCsv: CsvParseResult = BackupCodec.parseRecordsFromCsv(csvStr);
      expect(parsedCsv.records.length).assertEqual(1);
      expect(parsedCsv.records[0].contactName).assertEqual('林致远');
      expect(parsedCsv.records[0].note).assertEqual('备注,含逗号"测试"');
    });

    it('computes_analytics_and_widget_snapshot', 0, () => {
      const c1: Contact = new Contact();
      c1.id = 'c1';
      c1.name = '苏晚晴';
      c1.relationGroup = '同学';

      const r1: GiftRecord = new GiftRecord();
      r1.id = 'r1';
      r1.direction = GiftDirection.RECEIVE;
      r1.contactId = 'c1';
      r1.contactName = '苏晚晴';
      r1.relationGroup = '同学';
      r1.category = '婚礼';
      r1.amount = 1200;
      r1.eventDate = '2026-05-18';
      r1.repayStatus = RepayStatus.PENDING;

      const r2: GiftRecord = new GiftRecord();
      r2.id = 'r2';
      r2.direction = GiftDirection.GIVE;
      r2.contactId = 'c1';
      r2.contactName = '苏晚晴';
      r2.relationGroup = '同学';
      r2.category = '满月';
      r2.amount = 800;
      r2.eventDate = '2026-08-10';
      r2.repayStatus = RepayStatus.NONE;

      const rem: ReminderEvent = new ReminderEvent();
      rem.id = 'rem1';
      rem.title = '好友乔迁宴';
      rem.eventDate = '2026-12-25';
      rem.lunarDate = DateUtil.toLunarText(rem.eventDate);
      rem.status = ReminderStatus.UPCOMING;

      const overview: OverviewStats = AnalyticsEngine.computeOverview([r1, r2], 2026);
      expect(overview.totalReceived).assertEqual(1200);
      expect(overview.totalGiven).assertEqual(800);
      expect(overview.netBalance).assertEqual(400);
      expect(overview.pendingRepayCount).assertEqual(1);

      const snapshot: WidgetSnapshot = AnalyticsEngine.buildWidgetSnapshot([r1, r2], [rem], false, '2026-12-19');
      expect(snapshot.netText).assertEqual('+¥400');
      expect(snapshot.nextEventTitle).assertEqual('好友乔迁宴');
      expect(snapshot.nextEventDaysText).assertEqual('还有 6 天');
    });
  });
}
