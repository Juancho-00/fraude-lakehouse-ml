-- Gold no puede perder ni duplicar pagos.
with conteos as (
    select
        (select count(*) from {{ ref('transactions') }})       as silver,
        (select count(*) from {{ ref('payment_features') }})   as features,
        (select count(*) from {{ ref('fraud_labels') }})       as etiquetas,
        (select sum(payments) from {{ ref('daily_summary') }}) as resumen
)

select * from conteos
where features <> silver or etiquetas <> silver or resumen is distinct from silver
