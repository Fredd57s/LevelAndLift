package com.level_and_lift.auth.adapters.persistence;
import com.level_and_lift.auth.ports.outbound.Transactions;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import java.util.function.Supplier;
public class SpringTransactions implements Transactions {
    private final TransactionTemplate tx;
    public SpringTransactions(PlatformTransactionManager manager) { tx=new TransactionTemplate(manager); }
    public <T> T required(Supplier<T> action) { return tx.execute(status -> action.get()); }
}
