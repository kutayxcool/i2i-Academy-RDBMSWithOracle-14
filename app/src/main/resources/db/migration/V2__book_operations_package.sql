CREATE OR REPLACE TYPE book_row AS OBJECT (
    id              NUMBER,
    title           VARCHAR2(300),
    author_name     VARCHAR2(200),
    publisher_name  VARCHAR2(200)
);
/

CREATE OR REPLACE TYPE book_table AS TABLE OF book_row;
/

CREATE OR REPLACE PACKAGE book_operations AS

    FUNCTION parse_to_xml(p_raw IN VARCHAR2) RETURN CLOB;

    FUNCTION parse_to_json(p_raw IN VARCHAR2) RETURN CLOB;

    PROCEDURE insert_books(
        p_xml  IN CLOB,
        p_json IN CLOB
    );

    PROCEDURE fetch_all_books(
        p_cursor OUT SYS_REFCURSOR
    );

END book_operations;
/

CREATE OR REPLACE PACKAGE BODY book_operations AS

    -- 1) XML Parsing Function
    -- Ham format: "Baslik1~Yazar1~Yayinevi1#Baslik2~Yazar2~Yayinevi2#..."
    FUNCTION parse_to_xml(p_raw IN VARCHAR2) RETURN CLOB IS
        v_xml       CLOB := '<books>';
        v_record    VARCHAR2(1000);
        v_title     VARCHAR2(300);
        v_author    VARCHAR2(200);
        v_publisher VARCHAR2(200);
    BEGIN
        FOR i IN 1 .. REGEXP_COUNT(p_raw, '#') + 1 LOOP
            v_record    := REGEXP_SUBSTR(p_raw, '[^#]+', 1, i);
            v_title     := REGEXP_SUBSTR(v_record, '[^~]+', 1, 1);
            v_author    := REGEXP_SUBSTR(v_record, '[^~]+', 1, 2);
            v_publisher := REGEXP_SUBSTR(v_record, '[^~]+', 1, 3);

            v_xml := v_xml || '<book>'
                  || '<title>' || DBMS_XMLGEN.CONVERT(v_title) || '</title>'
                  || '<author>' || DBMS_XMLGEN.CONVERT(v_author) || '</author>'
                  || '<publisher>' || DBMS_XMLGEN.CONVERT(v_publisher) || '</publisher>'
                  || '</book>';
        END LOOP;

        v_xml := v_xml || '</books>';
        RETURN v_xml;
    END parse_to_xml;

    -- 2) JSON Parsing Function
    FUNCTION parse_to_json(p_raw IN VARCHAR2) RETURN CLOB IS
        v_json      CLOB := '[';
        v_record    VARCHAR2(1000);
        v_title     VARCHAR2(300);
        v_author    VARCHAR2(200);
        v_publisher VARCHAR2(200);
        v_count     PLS_INTEGER;
    BEGIN
        v_count := REGEXP_COUNT(p_raw, '#') + 1;

        FOR i IN 1 .. v_count LOOP
            v_record    := REGEXP_SUBSTR(p_raw, '[^#]+', 1, i);
            v_title     := REGEXP_SUBSTR(v_record, '[^~]+', 1, 1);
            v_author    := REGEXP_SUBSTR(v_record, '[^~]+', 1, 2);
            v_publisher := REGEXP_SUBSTR(v_record, '[^~]+', 1, 3);

            v_json := v_json || JSON_OBJECT(
                'title' VALUE v_title,
                'author' VALUE v_author,
                'publisher' VALUE v_publisher
            );

            IF i < v_count THEN
                v_json := v_json || ',';
            END IF;
        END LOOP;

        v_json := v_json || ']';
        RETURN v_json;
    END parse_to_json;

    -- 3) Data Insertion Procedure (XMLTABLE + JSON_TABLE + exception handling)
    PROCEDURE insert_books(
        p_xml  IN CLOB,
        p_json IN CLOB
    ) IS
        v_xml_count    PLS_INTEGER;
        v_json_count   PLS_INTEGER;
        v_author_id    NUMBER;
        v_publisher_id NUMBER;

        CURSOR c_xml_books IS
            SELECT title, author, publisher
            FROM XMLTABLE(
                '/books/book'
                PASSING XMLTYPE(p_xml)
                COLUMNS
                    title     VARCHAR2(300) PATH 'title',
                    author    VARCHAR2(200) PATH 'author',
                    publisher VARCHAR2(200) PATH 'publisher'
            );
    BEGIN
        SELECT COUNT(*) INTO v_xml_count FROM XMLTABLE(
            '/books/book' PASSING XMLTYPE(p_xml)
            COLUMNS title VARCHAR2(300) PATH 'title'
        );

        SELECT COUNT(*) INTO v_json_count FROM JSON_TABLE(
            p_json, '$[*]'
            COLUMNS (title VARCHAR2(300) PATH '$.title')
        );

        IF v_xml_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Insert edilecek kitap verisi bulunamadi (bos XML/JSON).');
        END IF;

        IF v_xml_count != v_json_count THEN
            RAISE_APPLICATION_ERROR(-20002, 'XML ve JSON verisi arasinda kayit sayisi uyusmuyor.');
        END IF;

        FOR rec IN c_xml_books LOOP
            IF rec.title IS NULL OR rec.author IS NULL OR rec.publisher IS NULL THEN
                RAISE_APPLICATION_ERROR(-20003, 'Eksik alan tespit edildi: baslik/yazar/yayinevi bos olamaz.');
            END IF;

            BEGIN
                SELECT id INTO v_author_id FROM authors WHERE name = rec.author;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    INSERT INTO authors (name) VALUES (rec.author) RETURNING id INTO v_author_id;
            END;

            BEGIN
                SELECT id INTO v_publisher_id FROM publishers WHERE name = rec.publisher;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    INSERT INTO publishers (name) VALUES (rec.publisher) RETURNING id INTO v_publisher_id;
            END;

            INSERT INTO books (title, author_id, publisher_id)
            VALUES (rec.title, v_author_id, v_publisher_id);
        END LOOP;

        COMMIT;

    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20099, 'Kitap ekleme islemi basarisiz, islem geri alindi: ' || SQLERRM);
    END insert_books;

    -- 4) Data Fetching Procedure (explicit Cursor -> SYS_REFCURSOR)
    PROCEDURE fetch_all_books(
        p_cursor OUT SYS_REFCURSOR
    ) IS
        CURSOR c_books IS
            SELECT b.id, b.title, a.name AS author_name, p.name AS publisher_name
            FROM books b
            JOIN authors a ON a.id = b.author_id
            JOIN publishers p ON p.id = b.publisher_id
            ORDER BY b.id;

        v_result book_table := book_table();
    BEGIN
        FOR rec IN c_books LOOP
            v_result.EXTEND;
            v_result(v_result.LAST) := book_row(rec.id, rec.title, rec.author_name, rec.publisher_name);
        END LOOP;

        OPEN p_cursor FOR SELECT * FROM TABLE(v_result);
    END fetch_all_books;

END book_operations;
/