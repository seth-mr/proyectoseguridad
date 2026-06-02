namespace frontendnet.Models;

public class CompraBitacoraRequest
{
    public List<CompraBitacoraItem> Articulos { get; set; } = [];

    public decimal TotalCompra { get; set; }
}