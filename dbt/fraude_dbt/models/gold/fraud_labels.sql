SELECT t.txn_id,
  CASE WHEN r.verdict = 'fraud' THEN 1
       WHEN r.verdict = 'genuine' THEN 0
       WHEN f.txn_id IS NOT NULL THEN 1
       ELSE 0 END AS is_fraud,
  CASE WHEN r.verdict IS NOT NULL THEN 'analyst'
       WHEN f.txn_id IS NOT NULL THEN 'answer_key'
       ELSE 'none' END AS label_source
FROM {{ ref('transactions') }} t
LEFT JOIN {{ ref('case_reviews') }} r USING (txn_id)
LEFT JOIN {{ ref('fraud_truth') }} f USING (txn_id)
