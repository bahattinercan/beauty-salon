const { expect } = require('chai');
const {
  parsePagination,
  paginationMeta,
  DEFAULT_PAGE,
  DEFAULT_LIMIT,
  MAX_LIMIT,
} = require('../src/utils/pagination');
const { paginate } = require('../src/utils/helpers');

// #17 — Paylaşılan sayfalama ayrıştırıcısı: NaN hiçbir zaman sorguya ulaşmamalı.
describe('Pagination parser (#17)', () => {
  it('verilmeyen değerlerde varsayılana düşer', () => {
    expect(parsePagination()).to.deep.equal({
      page: DEFAULT_PAGE,
      limit: DEFAULT_LIMIT,
      offset: 0,
    });
  });

  it('geçersiz değerlerde NaN yerine varsayılana düşer', () => {
    const result = parsePagination('abc', 'abc');
    expect(result).to.deep.equal({ page: 1, limit: 20, offset: 0 });
    expect(Number.isNaN(result.limit)).to.equal(false);
    expect(Number.isNaN(result.offset)).to.equal(false);
  });

  it('limit üst sınırda kırpılır', () => {
    expect(parsePagination(1, '500').limit).to.equal(MAX_LIMIT);
  });

  it('offset sayfadan türetilir', () => {
    expect(parsePagination('3', '10')).to.deep.equal({ page: 3, limit: 10, offset: 20 });
  });

  it('helpers.paginate aynı sözleşmeyi kullanır', () => {
    expect(paginate('2', '5')).to.deep.equal({ page: 2, limit: 5, offset: 5 });
    expect(paginate(undefined, undefined)).to.deep.equal({ page: 1, limit: 20, offset: 0 });
  });

  it('meta sayaçları total/limit üzerinden üretilir', () => {
    expect(paginationMeta(41, 2, 20)).to.deep.equal({ total: 41, page: 2, limit: 20, totalPages: 3 });
    expect(paginationMeta(0, 1, 20)).to.deep.equal({ total: 0, page: 1, limit: 20, totalPages: 0 });
  });
});
