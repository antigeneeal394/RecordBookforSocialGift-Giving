import { relationalStore } from '@kit.ArkData';
import { AppConstants, GiftDirection, RepayStatus } from '../constants/AppConstants';
import { GiftRecord } from '../model/GiftRecord';
import { RdbHelper } from './RdbHelper';

export class GiftRecordDao {
  async queryAll(): Promise<GiftRecord[]> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.orderByDesc('event_date').orderByDesc('created_at');
    const resultSet: relationalStore.ResultSet = await store.query(predicates);
    const list: GiftRecord[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async queryById(id: string): Promise<GiftRecord | null> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.equalTo('id', id);
    const resultSet: relationalStore.ResultSet = await store.query(predicates);
    try {
      if (resultSet.goToNextRow()) {
        return this.readRow(resultSet);
      }
    } finally {
      resultSet.close();
    }
    return null;
  }

  async queryByBookId(bookId: string): Promise<GiftRecord[]> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.equalTo('book_id', bookId).orderByDesc('event_date').orderByDesc('created_at');
    const resultSet: relationalStore.ResultSet = await store.query(predicates);
    const list: GiftRecord[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async queryByContactId(contactId: string): Promise<GiftRecord[]> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.equalTo('contact_id', contactId).orderByDesc('event_date').orderByDesc('created_at');
    const resultSet: relationalStore.ResultSet = await store.query(predicates);
    const list: GiftRecord[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async upsert(record: GiftRecord): Promise<void> {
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
  }

  async updateRepayStatus(id: string, status: RepayStatus): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.equalTo('id', id);
    const bucket: relationalStore.ValuesBucket = {
      repay_status: status,
      updated_at: Date.now()
    };
    await store.update(bucket, predicates);
  }

  async syncContactMeta(contactId: string, contactName: string, relationGroup: string): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.equalTo('contact_id', contactId);
    const bucket: relationalStore.ValuesBucket = {
      contact_name: contactName,
      relation_group: relationGroup,
      updated_at: Date.now()
    };
    await store.update(bucket, predicates);
  }

  async detachBook(bookId: string): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.equalTo('book_id', bookId);
    const bucket: relationalStore.ValuesBucket = {
      book_id: '',
      updated_at: Date.now()
    };
    await store.update(bucket, predicates);
  }

  async deleteById(id: string): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    predicates.equalTo('id', id);
    await store.delete(predicates);
  }

  async clearAll(): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_RECORDS);
    await store.delete(predicates);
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
    record.id = rs.getString(rs.getColumnIndex('id'));
    const dirRaw: string = rs.getString(rs.getColumnIndex('direction'));
    record.direction = dirRaw === GiftDirection.RECEIVE ? GiftDirection.RECEIVE : GiftDirection.GIVE;
    record.bookId = rs.getString(rs.getColumnIndex('book_id'));
    record.contactId = rs.getString(rs.getColumnIndex('contact_id'));
    record.contactName = rs.getString(rs.getColumnIndex('contact_name'));
    record.relationGroup = rs.getString(rs.getColumnIndex('relation_group'));
    record.category = rs.getString(rs.getColumnIndex('category'));
    record.amount = rs.getDouble(rs.getColumnIndex('amount'));
    record.eventDate = rs.getString(rs.getColumnIndex('event_date'));
    record.lunarDate = rs.getString(rs.getColumnIndex('lunar_date'));
    const repayRaw: string = rs.getString(rs.getColumnIndex('repay_status'));
    if (repayRaw === RepayStatus.PENDING) {
      record.repayStatus = RepayStatus.PENDING;
    } else if (repayRaw === RepayStatus.REPAID) {
      record.repayStatus = RepayStatus.REPAID;
    } else {
      record.repayStatus = RepayStatus.NONE;
    }
    record.note = rs.getString(rs.getColumnIndex('note'));
    record.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
    record.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
    return record;
  }
}
