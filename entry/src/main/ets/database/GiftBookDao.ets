import { relationalStore } from '@kit.ArkData';
import { AppConstants } from '../constants/AppConstants';
import { GiftBook } from '../model/GiftBook';
import { RdbHelper } from './RdbHelper';

export class GiftBookDao {
  async queryAll(): Promise<GiftBook[]> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
    predicates.orderByAsc('is_archived').orderByDesc('event_date').orderByDesc('updated_at');
    const resultSet: relationalStore.ResultSet = await store.query(predicates);
    const list: GiftBook[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async queryById(id: string): Promise<GiftBook | null> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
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

  async upsert(book: GiftBook): Promise<void> {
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
  }

  async deleteById(id: string): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
    predicates.equalTo('id', id);
    await store.delete(predicates);
  }

  async clearAll(): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_BOOKS);
    await store.delete(predicates);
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
    book.id = rs.getString(rs.getColumnIndex('id'));
    book.title = rs.getString(rs.getColumnIndex('title'));
    book.category = rs.getString(rs.getColumnIndex('category'));
    book.eventDate = rs.getString(rs.getColumnIndex('event_date'));
    book.lunarDate = rs.getString(rs.getColumnIndex('lunar_date'));
    book.coverColor = rs.getString(rs.getColumnIndex('cover_color'));
    book.note = rs.getString(rs.getColumnIndex('note'));
    book.isArchived = rs.getLong(rs.getColumnIndex('is_archived')) !== 0;
    book.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
    book.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
    return book;
  }
}
