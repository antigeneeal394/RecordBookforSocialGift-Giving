import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppConstants, GiftDirection, RepayStatus } from '../constants/AppConstants';
import { GiftRecord } from '../model/GiftRecord';
import { Logger } from '../utils/Logger';
import { RdbHelper } from './RdbHelper';
import { RdbReadUtil } from './RdbReadUtil';

export class GiftRecordDao {
  async queryAll(): Promise<GiftRecord[]> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.orderByDesc('event_date').orderByDesc('created_at');
      resultSet = await store.query(predicates);
      const list: GiftRecord[] = [];
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
      return list;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `queryAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询礼金记录失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async queryById(id: string): Promise<GiftRecord | null> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('id', id);
      resultSet = await store.query(predicates);
      if (resultSet.goToNextRow()) {
        return this.readRow(resultSet);
      }
      return null;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `queryById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询单笔礼金失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async queryByBookId(bookId: string): Promise<GiftRecord[]> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('book_id', bookId).orderByDesc('event_date').orderByDesc('created_at');
      resultSet = await store.query(predicates);
      const list: GiftRecord[] = [];
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
      return list;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `queryByBookId failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询礼簿明细失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async queryByContactId(contactId: string): Promise<GiftRecord[]> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('contact_id', contactId).orderByDesc('event_date').orderByDesc('created_at');
      resultSet = await store.query(predicates);
      const list: GiftRecord[] = [];
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
      return list;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `queryByContactId failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询亲友往来失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async upsert(record: GiftRecord): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const existing: GiftRecord | null = await this.queryById(record.id);
      const bucket: relationalStore.ValuesBucket = this.toValuesBucket(record);
      if (existing !== null) {
        const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
        predicates.equalTo('id', record.id);
        await store.update(bucket, predicates);
      } else {
        await store.insert(AppConstants.TABLE_RECORDS, bucket);
      }
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `upsert failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`保存礼金记录失败: ${err.message}`);
    }
  }

  async updateRepayStatus(id: string, status: RepayStatus): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('id', id);
      const bucket: relationalStore.ValuesBucket = {
        repay_status: status,
        updated_at: Date.now()
      };
      await store.update(bucket, predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `updateRepayStatus failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`更新还礼状态失败: ${err.message}`);
    }
  }

  async syncContactMeta(contactId: string, contactName: string, relationGroup: string): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('contact_id', contactId);
      const bucket: relationalStore.ValuesBucket = {
        contact_name: contactName,
        relation_group: relationGroup,
        updated_at: Date.now()
      };
      await store.update(bucket, predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `syncContactMeta failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`同步亲友记录信息失败: ${err.message}`);
    }
  }

  async detachBook(bookId: string): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('book_id', bookId);
      const bucket: relationalStore.ValuesBucket = {
        book_id: '',
        updated_at: Date.now()
      };
      await store.update(bucket, predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `detachBook failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`解除礼簿关联失败: ${err.message}`);
    }
  }

  async detachContact(contactId: string): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('contact_id', contactId);
      const bucket: relationalStore.ValuesBucket = {
        contact_id: '',
        updated_at: Date.now()
      };
      await store.update(bucket, predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `detachContact failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`解除亲友关联失败: ${err.message}`);
    }
  }

  async deleteById(id: string): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      predicates.equalTo('id', id);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `deleteById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`删除礼金记录失败: ${err.message}`);
    }
  }

  async clearAll(): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftRecordDao', `clearAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`清空礼金记录失败: ${err.message}`);
    }
  }

  private closeResultSet(resultSet: relationalStore.ResultSet | null): void {
    if (resultSet !== null) {
      try {
        resultSet.close();
      } catch (_closeErr) {
        Logger.warn('GiftRecordDao', 'Failed to close ResultSet');
      }
    }
  }

  private toValuesBucket(record: GiftRecord): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      id: record.id,
      direction: record.direction,
      book_id: record.bookId,
      contact_id: record.contactId,
      contact_name: record.contactName,
      relation_group: record.relationGroup,
      category: record.category,
      amount: record.amount,
      event_date: record.eventDate,
      lunar_date: record.lunarDate,
      repay_status: record.repayStatus,
      note: record.note,
      created_at: record.createdAt,
      updated_at: record.updatedAt
    };
    return bucket;
  }

  private readRow(rs: relationalStore.ResultSet): GiftRecord {
    const record: GiftRecord = new GiftRecord();
    record.id = RdbReadUtil.getString(rs, 'id', '');
    const dirRaw: string = RdbReadUtil.getString(rs, 'direction', GiftDirection.GIVE);
    record.direction = dirRaw === GiftDirection.RECEIVE ? GiftDirection.RECEIVE : GiftDirection.GIVE;
    record.bookId = RdbReadUtil.getString(rs, 'book_id', '');
    record.contactId = RdbReadUtil.getString(rs, 'contact_id', '');
    record.contactName = RdbReadUtil.getString(rs, 'contact_name', '');
    record.relationGroup = RdbReadUtil.getString(rs, 'relation_group', '朋友');
    record.category = RdbReadUtil.getString(rs, 'category', '其他');
    record.amount = RdbReadUtil.getDouble(rs, 'amount', 0);
    record.eventDate = RdbReadUtil.getString(rs, 'event_date', '');
    record.lunarDate = RdbReadUtil.getString(rs, 'lunar_date', '');
    const repayRaw: string = RdbReadUtil.getString(rs, 'repay_status', RepayStatus.NONE);
    if (repayRaw === RepayStatus.PENDING) {
      record.repayStatus = RepayStatus.PENDING;
    } else if (repayRaw === RepayStatus.REPAID) {
      record.repayStatus = RepayStatus.REPAID;
    } else {
      record.repayStatus = RepayStatus.NONE;
    }
    record.note = RdbReadUtil.getString(rs, 'note', '');
    record.createdAt = RdbReadUtil.getLong(rs, 'created_at', 0);
    record.updatedAt = RdbReadUtil.getLong(rs, 'updated_at', 0);
    return record;
  }
}
