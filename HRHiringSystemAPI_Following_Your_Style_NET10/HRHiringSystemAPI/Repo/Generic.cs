using HRHiringSystemAPI.Data;
using Microsoft.EntityFrameworkCore;

namespace HRHiringSystemAPI.Repo;

public class Generic<T>(AppDbContext db) : IGeneric<T> where T : class
{
    protected readonly AppDbContext DB = db;

    public IQueryable<T> Query() => DB.Set<T>();

    public async Task<T?> GetByIdAsync(int id, CancellationToken ct = default) => await DB.Set<T>().FindAsync([id], ct);

    public async Task AddAsync(T entity, CancellationToken ct = default) => await DB.Set<T>().AddAsync(entity, ct);

    public void Update(T entity) => DB.Set<T>().Update(entity);

    public void Remove(T entity) => DB.Set<T>().Remove(entity);

    public Task<int> SaveChangesAsync(CancellationToken ct = default) => DB.SaveChangesAsync(ct);
}
