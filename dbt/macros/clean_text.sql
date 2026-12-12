{# Some publishers escape their text twice, so names arrive as "Women&amp;#039;s". Undo the common entities. #}
{% macro clean_text(col) -%}
replace(replace(replace(replace(replace(replace({{ col }}, '&amp;', '&'), '&amp;', '&'), '&#039;', ''''), '&#39;', ''''), '&quot;', '"'), '&apos;', '''')
{%- endmacro %}
