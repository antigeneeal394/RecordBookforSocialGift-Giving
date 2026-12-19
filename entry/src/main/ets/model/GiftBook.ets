/**
 * 收礼礼簿（例如：结婚喜宴礼簿、宝宝满月酒礼簿、乔迁答谢宴礼簿）
 */
export class GiftBook {
  id: string = '';
  title: string = '';
  category: string = '婚礼';
  eventDate: string = '';
  lunarDate: string = '';
  coverColor: string = '#B82925';
  note: string = '';
  isArchived: boolean = false;
  createdAt: number = 0;
  updatedAt: number = 0;

  clone(): GiftBook {
    const copy: GiftBook = new GiftBook();
    copy.id = this.id;
    copy.title = this.title;
    copy.category = this.category;
    copy.eventDate = this.eventDate;
    copy.lunarDate = this.lunarDate;
    copy.coverColor = this.coverColor;
    copy.note = this.note;
    copy.isArchived = this.isArchived;
    copy.createdAt = this.createdAt;
    copy.updatedAt = this.updatedAt;
    return copy;
  }
}

export class GiftBookSummary {
  book: GiftBook = new GiftBook();
  totalAmount: number = 0;
  recordCount: number = 0;
  maxAmount: number = 0;
  avgAmount: number = 0;
}
