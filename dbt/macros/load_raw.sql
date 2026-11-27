{% macro load_raw() %}
  {#- Load any NEW bronze files into Snowflake RAW. COPY INTO skips files it has already loaded. -#}
  {% set loads = [
      ('LAND_REGISTRY__PRICE_PAID', 'source=land_registry/entity=price_paid/'),
      ('EPC__CERTIFICATES',         'source=epc/entity=certificates/'),
      ('AGENCY_PG__PROPERTIES',     'source=agency_pg/entity=properties/'),
      ('AGENCY_PG__GUESTS',         'source=agency_pg/entity=guests/'),
      ('AGENCY_PG__BOOKINGS',       'source=agency_pg/entity=bookings/'),
  ] %}
  {% for table, prefix in loads %}
    {% set sql %}
      copy into PROPERTYLENS.RAW.{{ table }} (raw, _file_name)
      from (select $1, metadata$filename from @PROPERTYLENS.RAW.BRONZE_STAGE/{{ prefix }})
      file_format = (type = parquet)
    {% endset %}
    {% do run_query(sql) %}
    {{ log("Loaded new files into RAW." ~ table, info=True) }}
  {% endfor %}
{% endmacro %}
