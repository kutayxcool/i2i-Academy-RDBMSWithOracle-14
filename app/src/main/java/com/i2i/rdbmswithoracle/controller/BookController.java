package com.i2i.rdbmswithoracle.controller;

import com.i2i.rdbmswithoracle.dto.BookDto;
import com.i2i.rdbmswithoracle.exception.BookImportException;
import com.i2i.rdbmswithoracle.service.BookService;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/books")
public class BookController {

    private final BookService bookService;

    public BookController(BookService bookService) {
        this.bookService = bookService;
    }

    @PostMapping(value = "/import", consumes = MediaType.TEXT_PLAIN_VALUE)
    public ResponseEntity<?> importBooks(@RequestBody String rawData) {
        try {
            bookService.importBooks(rawData);
            return ResponseEntity.ok(Map.of("message", "Kitaplar basariyla eklendi."));
        } catch (BookImportException e) {
            return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
        } catch (Exception e) {
            return ResponseEntity.internalServerError().body(Map.of("error", "Beklenmeyen hata: " + e.getMessage()));
        }
    }

    @GetMapping
    public ResponseEntity<List<BookDto>> getAllBooks() {
        return ResponseEntity.ok(bookService.fetchAllBooks());
    }
}
