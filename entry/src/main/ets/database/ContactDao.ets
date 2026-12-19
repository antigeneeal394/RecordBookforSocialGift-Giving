import { relationalStore } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppConstants } from '../constants/AppConstants';
import { Contact } from '../model/Contact';
import { Logger } from '../utils/Logger';
import { RdbHelper } from './RdbHelper';

export class ContactDao {
  async queryAll(): Promise<Contact[]> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
      predicates.orderByDesc('updated_at');
      resultSet = await store.query(predicates);
      const list: Contact[] = [];
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
      return list;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ContactDao', `queryAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询亲友列表失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async queryById(id: string): Promise<Contact | null> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
      predicates.equalTo('id', id);
      resultSet = await store.query(predicates);
      if (resultSet.goToNextRow()) {
        return this.readRow(resultSet);
      }
      return null;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ContactDao', `queryById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`查询亲友详情失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async findByName(name: string): Promise<Contact | null> {
    let resultSet: relationalStore.ResultSet | null = null;
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
      predicates.equalTo('name', name.trim());
      resultSet = await store.query(predicates);
      if (resultSet.goToNextRow()) {
        return this.readRow(resultSet);
      }
      return null;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ContactDao', `findByName failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`按姓名查找亲友失败: ${err.message}`);
    } finally {
      this.closeResultSet(resultSet);
    }
  }

  async upsert(contact: Contact): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const existing: Contact | null = await this.queryById(contact.id);
      const bucket: relationalStore.ValuesBucket = this.toValuesBucket(contact);
      if (existing !== null) {
        const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
        predicates.equalTo('id', contact.id);
        await store.update(bucket, predicates);
      } else {
        await store.insert(AppConstants.TABLE_CONTACTS, bucket);
      }
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ContactDao', `upsert failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`保存亲友档案失败: ${err.message}`);
    }
  }

  async deleteById(id: string): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
      predicates.equalTo('id', id);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ContactDao', `deleteById failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`删除亲友档案失败: ${err.message}`);
    }
  }

  async clearAll(): Promise<void> {
    try {
      const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
      await store.delete(predicates);
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ContactDao', `clearAll failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`清空亲友档案失败: ${err.message}`);
    }
  }

  private closeResultSet(resultSet: relationalStore.ResultSet | null): void {
    if (resultSet !== null) {
      try {
        resultSet.close();
      } catch (_closeErr) {
        Logger.warn('ContactDao', 'Failed to close ResultSet');
      }
    }
  }

  private toValuesBucket(contact: Contact): relationalStore.ValuesBucket {
    const bucket: relationalStore.ValuesBucket = {
      id: contact.id,
      name: contact.name,
      relation_group: contact.relationGroup,
      phone: contact.phone,
      note: contact.note,
      created_at: contact.createdAt,
      updated_at: contact.updatedAt
    };
    return bucket;
  }

  private readRow(rs: relationalStore.ResultSet): Contact {
    try {
      const contact: Contact = new Contact();
      contact.id = rs.getString(rs.getColumnIndex('id'));
      contact.name = rs.getString(rs.getColumnIndex('name'));
      contact.relationGroup = rs.getString(rs.getColumnIndex('relation_group'));
      contact.phone = rs.getString(rs.getColumnIndex('phone'));
      contact.note = rs.getString(rs.getColumnIndex('note'));
      contact.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
      contact.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
      return contact;
    } catch (e) {
      const err: BusinessError = e as BusinessError;
      Logger.error('ContactDao', `readRow failed: code=${err.code}, msg=${err.message}`);
      throw new Error(`读取亲友数据失败: ${err.message}`);
    }
  }
}
