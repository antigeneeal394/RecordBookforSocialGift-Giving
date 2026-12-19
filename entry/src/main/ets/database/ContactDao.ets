import { relationalStore } from '@kit.ArkData';
import { AppConstants } from '../constants/AppConstants';
import { Contact } from '../model/Contact';
import { RdbHelper } from './RdbHelper';

export class ContactDao {
  async queryAll(): Promise<Contact[]> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
    predicates.orderByDesc('updated_at');
    const resultSet: relationalStore.ResultSet = await store.query(predicates);
    const list: Contact[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(this.readRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  async queryById(id: string): Promise<Contact | null> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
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

  async findByName(name: string): Promise<Contact | null> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
    predicates.equalTo('name', name.trim());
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

  async upsert(contact: Contact): Promise<void> {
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
  }

  async deleteById(id: string): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
    predicates.equalTo('id', id);
    await store.delete(predicates);
  }

  async clearAll(): Promise<void> {
    const store: relationalStore.RdbStore = RdbHelper.getInstance().getStore();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates(AppConstants.TABLE_CONTACTS);
    await store.delete(predicates);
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
    const contact: Contact = new Contact();
    contact.id = rs.getString(rs.getColumnIndex('id'));
    contact.name = rs.getString(rs.getColumnIndex('name'));
    contact.relationGroup = rs.getString(rs.getColumnIndex('relation_group'));
    contact.phone = rs.getString(rs.getColumnIndex('phone'));
    contact.note = rs.getString(rs.getColumnIndex('note'));
    contact.createdAt = rs.getLong(rs.getColumnIndex('created_at'));
    contact.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
    return contact;
  }
}
