namespace HRHiringSystemAPI.Repo;

/// <summary>
/// Generic repository kept from the original project style. Used for simple reference data
/// (departments, training programs). It no longer calls SaveChanges per operation: the caller
/// commits once via <see cref="SaveChangesAsync"/>, so several changes share one transaction.
/// Workflow-heavy features use dedicated services with the DbContext directly.
/// </summary>
public interface IGeneric<T> where T : class
{
    IQueryable<T> Query();
    Task<T?> GetByIdAsync(int id, CancellationToken ct = default);
    Task AddAsync(T entity, CancellationToken ct = default);
    void Update(T entity);
    void Remove(T entity);
    Task<int> SaveChangesAsync(CancellationToken ct = default);
}
