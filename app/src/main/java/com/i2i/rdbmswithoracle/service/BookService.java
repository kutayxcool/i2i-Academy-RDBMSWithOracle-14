package com.i2i.rdbmswithoracle.service;

import com.i2i.rdbmswithoracle.dto.BookDto;
import com.i2i.rdbmswithoracle.exception.BookImportException;
import oracle.jdbc.OracleTypes;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.sql.CallableStatement;
import java.sql.ResultSet;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;

@Service
public class BookService {

    private final JdbcTemplate jdbcTemplate;

    public BookService(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    // Ham stringi PL/SQL paketine gonderir: once XML/JSON'a cevirir, sonra ekleme prosedurunu cagirir
    public void importBooks(String rawData) {
        try {
            jdbcTemplate.execute((ConnectionCallback<Void>) connection -> {
                String xml;
                String json;

                try (CallableStatement xmlCall = connection.prepareCall("{ ? = call BOOK_OPERATIONS.PARSE_TO_XML(?) }")) {
                    xmlCall.registerOutParameter(1, Types.CLOB);
                    xmlCall.setString(2, rawData);
                    xmlCall.execute();
                    xml = xmlCall.getString(1);
                }

                try (CallableStatement jsonCall = connection.prepareCall("{ ? = call BOOK_OPERATIONS.PARSE_TO_JSON(?) }")) {
                    jsonCall.registerOutParameter(1, Types.CLOB);
                    jsonCall.setString(2, rawData);
                    jsonCall.execute();
                    json = jsonCall.getString(1);
                }

                try (CallableStatement insertCall = connection.prepareCall("{ call BOOK_OPERATIONS.INSERT_BOOKS(?, ?) }")) {
                    insertCall.setString(1, xml);
                    insertCall.setString(2, json);
                    insertCall.execute();
                }

                return null;
            });
        } catch (DataAccessException e) {
            // PL/SQL tarafinda RAISE_APPLICATION_ERROR ile firlatilan ozel hata buraya duser
            Throwable root = e.getRootCause();
            String message = (root != null) ? root.getMessage() : e.getMessage();
            throw new BookImportException(message, e);
        }
    }

    // Explicit cursor ile doldurulmus REF CURSOR'u okuyup DTO listesine cevirir
    public List<BookDto> fetchAllBooks() {
        return jdbcTemplate.execute((ConnectionCallback<List<BookDto>>) connection -> {
            List<BookDto> books = new ArrayList<>();
            try (CallableStatement call = connection.prepareCall("{ call BOOK_OPERATIONS.FETCH_ALL_BOOKS(?) }")) {
                call.registerOutParameter(1, OracleTypes.CURSOR);
                call.execute();
                try (ResultSet rs = (ResultSet) call.getObject(1)) {
                    while (rs.next()) {
                        books.add(new BookDto(
                                rs.getLong("ID"),
                                rs.getString("TITLE"),
                                rs.getString("AUTHOR_NAME"),
                                rs.getString("PUBLISHER_NAME")
                        ));
                    }
                }
            }
            return books;
        });
    }
}
