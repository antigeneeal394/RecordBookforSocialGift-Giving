import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppConstants } from '../constants/AppConstants';
import { GiftBook } from '../model/GiftBook';
import { Logger } from '../utils/Logger';
import { RdbHelper } from './RdbHelper';
import { RdbReadUtil } from './RdbReadUtil';

export class GiftBookDao {
  async queryAll(): Promise<GiftBook[]> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
      predicates.orderByAsc('is_archived').orderByDesc('event_date').orderByDesc('updated_at');
      resultSet = await store.query(predicates);
      const list: GiftBook[] = [];
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
      return list;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftBookDao', `queryAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询礼簿列表失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async queryById(id: string): Promise<GiftBook | null> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
      predicates.equalTo('id', id);
      resultSet = await store.query(predicates);
      if (resultSet.goToNextRow()) {
        return this.readRow(resultSet);
      }
      return null;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftBookDao', `queryById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询礼簿详情失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async upsert(book: GiftBook): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const existing: GiftBook | null = await this.queryById(book.id);
      const bucket: relationalStore.ValuesBucket = this.toValuesBucket(book);
      if (existing !== null) {
        const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
        predicates.equalTo('id', book.id);
        await store.update(bucket, predicates);
      } else {
        await store.insert(AppConstants.TABLE_BOOKS, bucket);
      }
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftBookDao', `upsert failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`保存礼簿失败: ${err.message}`);
    }
  }

  async deleteById(id: string): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
      predicates.equalTo('id', id);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftBookDao', `deleteById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`删除礼簿失败: ${err.message}`);
    }
  }

  async clearAll(): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('GiftBookDao', `clearAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`清空礼簿失败: ${err.message}`);
    }
  }

  private closeResultSet(resultSet: relationalStore.ResultSet | null): void {
    if (resultSet !== null) {
      try {
        resultSet.close();
      } catch (_closeErr) {
        Logger.warn('GiftBookDao', 'Failed to close ResultSet');
      }
    }
  }

  private toValuesBucket(book: GiftBook): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      id: book.id,
      title: book.title,
      category: book.category,
      event_date: book.eventDate,
      lunar_date: book.lunarDate,
      cover_color: book.coverColor,
      note: book.note,
      is_archived: book.isArchived ? 1 : 0,
      created_at: book.createdAt,
      updated_at: book.updatedAt
    };
    return bucket;
  }

  private readRow(rs: relationalStore.ResultSet): GiftBook {
    const book: GiftBook = new GiftBook();
    book.id = RdbReadUtil.getString(rs, 'id', '');
    book.title = RdbReadUtil.getString(rs, 'title', '');
    book.category = RdbReadUtil.getString(rs, 'category', '婚礼');
    book.eventDate = RdbReadUtil.getString(rs, 'event_date', '');
    book.lunarDate = RdbReadUtil.getString(rs, 'lunar_date', '');
    book.coverColor = RdbReadUtil.getString(rs, 'cover_color', '#B82925');
    book.note = RdbReadUtil.getString(rs, 'note', '');
    book.isArchived = RdbReadUtil.getLong(rs, 'is_archived', 0) !== 0;
    book.createdAt = RdbReadUtil.getLong(rs, 'created_at', 0);
    book.updatedAt = RdbReadUtil.getLong(rs, 'updated_at', 0);
    return book;
  }
}
